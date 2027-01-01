; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/script.x -- script and scriptreplay: a terminal session kept, and played back
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2027 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; util-linux/script.c and util-linux/scriptreplay.c.  script runs $SHELL, or
; /bin/sh, on a pseudo-terminal: -i, or -c PROG.  What is typed goes to it,
; and what it writes goes to standard output and to OUTFILE, until it ends;
; the status is 0 whatever its own was.  With -t each read of its output is a
; line of timing, the seconds since the last and the bytes read, the first
; counted from the start of the second script started in.  Output read after
; the shell has ended is timed too, where busybox copies it untimed.
;
; The files are opened before the shell starts and before the terminal is
; made raw, so one that cannot be opened leaves both alone; busybox opens
; OUTFILE after.
;
; scriptreplay reads a timing file as fscanf's "%lf %lu\n" does, decimal
; numbers only, and stops at the first thing that is not one.  It waits each
; delay, divided by DIVISOR, and copies that many bytes of the typescript.
; The wait is usleep's, a useconds_t, as busybox on arm64 converts to it:
; nothing for a delay below 0, and 4294.967295 seconds at most, which is what a
; DIVISOR of 0 makes of any.  C leaves both undefined, and on x86-64 busybox
; waits 4286 seconds for -9 and not at all for a DIVISOR of 0.

(module coreutils/script)

(import x/core/doors ptr->int type-make-instance)
(import x/num/float float str->float)
(import x/repl/term)
(import x/sys/pty)
(import coreutils/cli cu-last-valued cu-optional cu-opts cu-usage)
(import coreutils/inetd in-call in-errtext)
(import coreutils/prims byte-at byte-len cu-int->ptr cu-int->str cu-libc-sym cu-ptr-call
  cu-ptr-ref cu-stdin-to-command! cu-str->ptr cu-sweep-tick! file-close file-err-sym
  file-err-text file-open-append file-open-or-err file-open-read file-open-write file-write
  length reverse str-make-raw string=? sys-close sys-execv sys-exit sys-fork sys-getenv
  sys-poll sys-signal sys-sleep sys-usleep vec-make vec-ref vec-set!)
(import coreutils/signal ts-signal-number)
(import coreutils/text cu-num-prefix)

(def %sc-fail
  (fn (_ applet msg)
    (do (file-write 2 (%str-concat (list applet ": " msg "\n"))) 1)))

(def %sc-no-open
  (fn (_ applet path err)
    (%sc-fail applet (%str-concat (list "can't open '" path "': " (file-err-text err))))))

; --- reads and writes -----------------------------------------------------------

; busybox's COMMON_BUFSIZE: the most one timing line counts
(def %sc-size 1024)

(def %sc-errno (fn (_ r) (file-err-sym (Err from-errno (Err errno-of r) (lit read) ()))))

; a read of FD into BUF: its count, 0 at the end or a failure, and -1 where
; there is nothing yet
(def %sc-read
  (fn (_ fd buf)
    (def r (in-call (cu-ptr-call (cu-libc-sym "read") fd (cu-str->ptr buf) %sc-size)))
    (if (>= r 0) r
      (let ((e (%sc-errno r))) (if (if (eq? e (lit eagain)) #t (eq? e (lit eintr))) -1 0)))))

; the N bytes at the address P written to FD, a signal passed over; answers
; nil, or the text of the error that stopped it
(def %sc-write-at
  (fn (self fd p n)
    (if (<= n 0) ()
      (let ((w (in-call (cu-ptr-call (cu-libc-sym "write") fd (cu-int->ptr p) n))))
        (if (>= w 0) (self fd (+ p w) (- n w))
          (let ((why (Err from-errno (Err errno-of w) (lit write) ())))
            (if (eq? (file-err-sym why) (lit eintr)) (self fd p n) (file-err-text why))))))))

(def %sc-write (fn (_ fd buf n) (%sc-write-at fd (ptr->int (cu-str->ptr buf)) n)))

; --- script ---------------------------------------------------------------------

; the time from A to B, each (SECONDS . MICROSECONDS), as printf's %f
(def %sc-seconds
  (fn (_ a b)
    (def us (+ (* (- (first b) (first a)) 1000000) (- (rest b) (rest a))))
    (def n (if (< us 0) (- 0 us) us))
    (def frac (% n 1000000))
    (%str-concat
      (list (if (< us 0) "-" "") (cu-int->str (/ (- n frac) 1000000)) "."
            (Str8 sub 1 6 (cu-int->str (+ 1000000 frac)))))))

; the shell in the child, on the terminal TTY, with the settings and window of
; the terminal script was started on, where it was
(def %sc-child
  (fn (_ tty saved window argv)
    (unless (Pty attach! tty (first window) (rest window)) (sys-exit 1))
    (Term restore! 0 saved)
    (def e (sys-execv (first argv) argv))
    (file-write 2 (%str-concat
      (list "script: " (first argv) ": " (file-err-text (Err from-errno e (lit exec) (first argv))) "\n")))
    (sys-exit 1)))

; the session: M the terminal's controlling side, OUT the typescript, TIMES
; the timing's descriptor or nil, CHLD SIGCHLD's number.  It ends when the
; terminal does, or when the shell does and what it had written is copied:
; a program it left behind may hold the terminal open.
(def %sc-session
  (fn (_ m out times chld)
    (def buf (str-make-raw %sc-size))
    (def copy
      (fn (_ n last)
        (def now (Sys time-of-day))
        (unless (null? times)
          (file-write times (%str-concat (list (%sc-seconds last now) " " (cu-int->str n) "\n"))))
        (%sc-write 1 buf n)
        (%sc-write out buf n)
        now))
    ; at most this many reads, so a program left behind cannot keep it here
    (def drain
      (fn (self left last)
        (let ((n (if (= left 0) 0 (%sc-read m buf))))
          (when (> n 0) (self (- left 1) (copy n last))))))
    (def turn
      (fn (self keys? last)
        (cu-sweep-tick! 0)
        (def ready
          (sys-poll (pair (pair m (list (lit in))) (if keys? (list (pair 0 (list (lit in)))) ())) 1000))
        (def on? (fn (_ fd) (pair? (List filter (fn (_ r) (= (first r) fd)) ready))))
        (def got (if (on? m) (%sc-read m buf) -1))
        (def then (if (> got 0) (copy got last) last))
        (def typed (if (if (= got 0) #f (on? 0)) (%sc-read 0 buf) -1))
        (when (> typed 0) (%sc-write m buf typed))
        (match
          ((= got 0) ())
          ((Sys take-signal chld) (drain 998 then))
          (#t (self (if keys? (not (= typed 0)) #f) then)))))
    (turn #t (pair (first (Sys time-of-day)) 0))))

; the session run, its files open; the terminal is put back as it was
(def %sc-run
  (fn (_ argv out times)
    (def pty (Pty open))
    (if (null? pty) (%sc-fail "script" "can't find free pty")
      (let ((m (first pty)) (chld (ts-signal-number "CHLD")) (size (Term measure 0)))
        (def saved (Term raw! 0))
        (Sys catch-signal chld)
        (def pid (sys-fork))
        (when (= pid 0)
          (do (sys-signal chld 0)
              (sys-close m)
              (sys-close out)
              (unless (if (null? times) #t (= times 2)) (sys-close times))
              (%sc-child (rest pty) saved (if (null? size) (pair 0 0) size) argv)))
        (unless (< pid 0)
          (do (Sys nonblock! m) (%sc-session m out times chld)))
        (Term restore! 0 saved)
        (sys-signal chld 0)
        (sys-close m)
        (if (< pid 0) (%sc-fail "script" "vfork: Resource temporarily unavailable") 0)))))

; script [-afq] [-t[FILE]] [-c PROG] [OUTFILE]
(def cu-script
  (fn (_ argv stdin-thunk)
    (def o (cu-opts "script" argv))
    (def times-file (rest (cu-optional "script" argv)))
    (def ops (Opts operands o))
    (def name (if (null? ops) "typescript" (first ops)))
    (def shell (let ((s (sys-getenv "SHELL"))) (if (if (null? s) #t (string=? s "")) "/bin/sh" s)))
    ; each option by its letter or its long name; of two -c, the later
    (def on? (fn (_ short long) (if (Opts on? o short) #t (Opts on? o long))))
    (def prog (let ((by (cu-last-valued o (list "-c" "--command")))) (if (null? by) () (Opts value o by))))
    (def say
      (fn (_ what)
        (unless (on? "-q" "--quiet") (file-write 1 (%str-concat (list "Script " what ", file is " name "\n"))))))
    (if (> (length ops) 1) (cu-usage "script")
      (do
        (cu-stdin-to-command!)
        (say "started")
        (def times
          (match ((not (on? "-t" "--timing")) ()) ((null? times-file) 2)
                 (#t (file-open-or-err file-open-write times-file))))
        (if (Err err? times) (%sc-no-open "script" times-file times)
          (let ((out (file-open-or-err (if (on? "-a" "--append") file-open-append file-open-write) name)))
            (if (Err err? out) (%sc-no-open "script" name out)
              (let ((st (%sc-run (pair shell (if (null? prog) (list "-i") (list "-c" prog))) out times)))
                (do (file-close out)
                    (when (= st 0) (say "done"))
                    st)))))))))

; --- scriptreplay ---------------------------------------------------------------

; the bytes READ! answers, a buffer and a count at a time, one by one: called
; with #f the next byte, left where it is, or -1 at the end; with #t it is taken
(def %sr-bytes
  (fn (_ read!)
    (def at (vec-make 3 0))          ; the buffer, its count, the next byte's place
    (def fill!
      (fn (_)
        (let ((r (read!)))
          (do (vec-set! at 0 (first r)) (vec-set! at 1 (rest r)) (vec-set! at 2 0)))))
    (fn (_ take?)
      (when (= (vec-ref at 2) (vec-ref at 1)) (fill!))
      (let ((i (vec-ref at 2)))
        (if (= i (vec-ref at 1)) -1
          (do (when take? (vec-set! at 2 (+ i 1)))
              (cu-ptr-ref (cu-str->ptr (vec-ref at 0)) i 1)))))))

(def %sr-digit? (fn (_ c) (if (>= c #\0) (<= c #\9) #f)))
(def %sr-space? (fn (_ c) (if (= c 32) #t (if (>= c 9) (<= c 13) #f))))
(def %sr-skip-space! (fn (self src) (when (%sr-space? (src #f)) (do (src #t) (self src)))))

; the digits next in SRC put onto ACC, last first
(def %sr-digits! (fn (self src acc) (if (%sr-digit? (src #f)) (self src (pair (src #t) acc)) acc)))

; a sign, if one is next, put onto ACC
(def %sr-sign!
  (fn (_ src acc) (let ((c (src #f))) (if (if (= c #\-) #t (= c #\+)) (pair (src #t) acc) acc))))

; fscanf's %lf: the number next in SRC as text, past any blanks, or nil
(def %sr-number!
  (fn (_ src)
    (%sr-skip-space! src)
    (def sign (%sr-sign! src ()))
    (def whole (%sr-digits! src sign))
    (def dot? (= (src #f) #\.))
    (def all (if dot? (%sr-digits! src (pair (src #t) whole)) whole))
    (def count (- (length all) (+ (length sign) (if dot? 1 0))))
    (def e? (if (> count 0) (= (| (src #f) 32) #\e) #f))
    (def power (if e? (let ((to (%sr-sign! src (pair (src #t) all)))) (pair to (%sr-digits! src to))) ()))
    (match
      ((= count 0) ())
      ((not e?) (bytes->str (reverse all)))
      ((= (length (rest power)) (length (first power))) ())
      (#t (bytes->str (reverse (rest power)))))))

; TEXT, as %sr-number! answers it, as a float: strtod takes the .5 and +5
; that Float from, which reads x's own numbers, does not
(def %sr-float (fn (_ text) (type-make-instance float (str->float text))))

; fscanf's %lu, as the count bb_copyfd_exact_size makes of it: a number below
; 0 is as many bytes as the same number above; nil where there is no number
(def %sr-count!
  (fn (_ src)
    (%sr-skip-space! src)
    (let ((sign (%sr-sign! src ())))
      (let ((ds (%sr-digits! src ()))) (if (null? ds) () (cu-num-prefix (bytes->str (reverse ds))))))))

; UINT32_MAX, the longest usleep waits, in microseconds
(def %sr-longest (%sr-float "4294967295"))
(def %sr-million (Float from 1000000))

; the wait for DELAY seconds played DIVISOR times as fast, both floats
(def %sr-wait!
  (fn (_ delay divisor)
    (def zero (Float from 0))
    (def us
      (match
        ((Float = delay zero) zero)
        ((Float = divisor zero) (if (Float < zero delay) %sr-longest zero))
        (#t (Float / (Float * delay %sr-million) divisor))))
    (def capped (if (Float < %sr-longest us) %sr-longest us))
    (when (Float < zero capped)
      (let ((whole (Float ->int (Float / capped %sr-million))))
        (do (when (> whole 0) (sys-sleep whole))
            (sys-usleep (Float ->int (Float - capped (Float * (Float from whole) %sr-million)))))))))

; N bytes of FD to standard output: 0, or 1 and why not
(def %sr-copy
  (fn (self fd buf n)
    (if (= n 0) 0
      (let ((r (in-call (cu-ptr-call (cu-libc-sym "read") fd (cu-str->ptr buf) (if (< n %sr-size) n %sr-size)))))
        (match
          ((< r 0) (%sc-fail "scriptreplay" (%str-concat (list "read error: " (in-errtext r)))))
          ((= r 0) (%sc-fail "scriptreplay" "short read"))
          (#t (let ((why (%sc-write 1 buf r)))
                (if (null? why) (self fd buf (- n r))
                  (%sc-fail "scriptreplay" (%str-concat (list "write error: " why)))))))))))
(def %sr-size 4096)

; scriptreplay TIMINGFILE [TYPESCRIPT [DIVISOR]]
(def cu-scriptreplay
  (fn (_ argv stdin-thunk)
    (def name (if (> (length argv) 1) (first (rest argv)) "typescript"))
    ; DIVISOR as atof reads it: the number it starts with, or 0
    (def divisor
      (if (< (length argv) 3) (Float from 1)
        (let ((s (List ref 2 argv)))
          (def given (list (pair s (byte-len s))))
          (def n (%sr-number! (%sr-bytes (fn (_)
            (if (null? given) (pair "" 0) (let ((r (first given))) (do (set! given ()) r)))))))
          (if (null? n) (Float from 0) (%sr-float n)))))
    (def play
      (fn (_ times script)
        (def src (%sr-bytes (fn (_)
          (let ((buf (str-make-raw %sc-size))) (let ((n (%sc-read times buf))) (pair buf (if (< n 0) 0 n)))))))
        (def buf (str-make-raw %sr-size))
        (let go ()
          (cu-sweep-tick! 0)
          (let ((delay (%sr-number! src)))
            (let ((n (if (null? delay) () (%sr-count! src))))
              (if (null? n) 0
                (do (%sr-wait! (%sr-float delay) divisor)
                    (if (= (%sr-copy script buf n) 0) (go) 1))))))))
    (if (null? argv) (cu-usage "scriptreplay")
      (let ((times (file-open-or-err file-open-read (first argv))))
        (if (Err err? times) (%sc-no-open "scriptreplay" (first argv) times)
          (let ((script (file-open-or-err file-open-read name)))
            (if (Err err? script) (do (file-close times) (%sc-no-open "scriptreplay" name script))
              (let ((st (play times script)))
                (do (file-close times) (file-close script) st)))))))))

(provide coreutils/script cu-script cu-scriptreplay)
