; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/sys2.x -- the busybox expansion, system half
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; true false env printenv sleep date which xargs test.

(module coreutils/sys2)

(import coreutils/cli cu-missing-operand cu-opts)
(import coreutils/prims append byte-at byte-len cu-lines cu-member-s?
  cu-stdin-to-command! cu-words-line file-close file-err-sym file-err-text
  file-exists? file-open-or-err file-open-read file-read-fd file-write filter
  map proc-run reverse set-first! string-append string=?
  substring sys-environ sys-exec sys-exec-or-err sys-exit sys-fork sys-getenv
  sys-setenv sys-unsetenv sys-wait sys-wait-status)
(import coreutils/text cu-delim-fields-said cu-num-prefix cu-print-fields
  cu-print-lines cu-read-said cu-says cu-sleep-for cu-sleep-us cu-split-byte)

(def cu-true (fn (_ argv stdin-thunk) 0))
(def cu-false (fn (_ argv stdin-thunk) 1))

; Is "NAME=VALUE" one of NAMES?
(def %cu-env-named?
  (fn (_ entry names)
    (def end (byte-len entry))
    (def eq
      (let ((go (fn (self i)
                  (if (>= i end) (- 0 1)
                    (if (= (byte-at entry i) 61) i (self (+ i 1)))))))
        (go 0)))
    (if (< eq 0) #f
      (let ((nm (substring entry 0 eq)))
        (let ((go (fn (self l)
                    (if (null? l) #f
                      (if (string=? (first l) nm) #t (self (rest l)))))))
          (go names))))))

; env [-i] [-0] [-u NAME]... [-] [NAME=VALUE]... [COMMAND [ARG]...]
;
; -i starts from an empty environment, and so does a - before the operands; -u
; drops a name; each NAME=VALUE replaces its name where it stands, or is added
; at the end, as setenv places it.  The options end at the first operand, so a
; command's own options stay its own.  With no command the environment is
; printed, one entry to a line or, under -0, each ended with a NUL -- which is
; what lets a value hold a newline.  A command runs in a child given those
; changes and the caller's standard input, and env answers how it ended: its
; status, 127 when there is no such command, 126 when it cannot be run.

; the NAME of a NAME=VALUE entry, and its VALUE
(def %cu-env-name
  (fn (_ e) (first (%cu-env-cut e))))
(def %cu-env-value
  (fn (_ e) (rest (%cu-env-cut e))))
(def %cu-env-cut
  (fn (_ e)
    (let ((at (%cu-env-eq-at e 0)))
      (if (< at 0) (pair e "")
        (pair (substring e 0 at) (substring e (+ at 1) (byte-len e)))))))
(def %cu-env-eq-at
  (fn (self e i)
    (match
      ((>= i (byte-len e)) (- 0 1))
      ((= (byte-at e i) 61) i)                                    ; =
      (#t (self e (+ i 1))))))

; env's arguments with each -0 before the operands taken out, and whether there
; was one: (ZERO? . ARGUMENTS).  Opts reads -0 as a number, which would end the
; options early.  -u takes the argument after it.
(def %cu-env-zero
  (fn (self as acc zero?)
    (match
      ((null? as) (pair zero? (reverse acc)))
      ((string=? (first as) "-0") (self (rest as) acc #t))
      ((if (string=? (first as) "-u") (pair? (rest as)) #f)
        (self (rest (rest as)) (pair (first (rest as)) (pair "-u" acc)) zero?))
      ((if (> (byte-len (first as)) 1)
         (if (= (byte-at (first as) 0) 45) (not (string=? (first as) "--")) #f)
         #f)
        (self (rest as) (pair (first as) acc) zero?))
      (#t (pair zero? (append (reverse acc) as))))))

; the leading NAME=VALUE operands, and what follows them: (SETS . COMMAND)
(def %cu-env-sets
  (fn (self ops sets)
    (if (if (pair? ops) (>= (%cu-env-eq-at (first ops) 0) 0) #f)
      (self (rest ops) (pair (first ops) sets))
      (pair (reverse sets) ops))))

; ENTRIES with SET's name holding SET's value: in its place, or at the end
(def %cu-env-put
  (fn (_ entries set)
    (let ((name (%cu-env-name set)))
      (if (%cu-env-named? set (map %cu-env-name entries))
        (map (fn (_ e) (if (string=? (%cu-env-name e) name) set e)) entries)
        (append entries (list set))))))

(def %cu-env-apply
  (fn (self entries sets)
    (if (null? sets) entries (self (%cu-env-put entries (first sets)) (rest sets)))))

; The child that becomes COMMAND: its own environment changed, the caller's
; standard input put back, then exec.  A command exec refuses is named with the
; reason.  Every path ends in an exit, so nothing returns into the applet.
(def %cu-env-child
  (fn (_ clear? drop sets cmd)
    (do (guard (_ (sys-exit 125))
          (do (if clear?
                (map (fn (_ e) (sys-unsetenv (%cu-env-name e))) (sys-environ))
                ())
              (map sys-unsetenv drop)
              (map (fn (_ s) (sys-setenv (%cu-env-name s) (%cu-env-value s))) sets)
              (cu-stdin-to-command!)
              (let ((e (sys-exec-or-err (first cmd) (rest cmd))))
                (do (file-write 2
                      (%str-concat
                        (list "env: '" (first cmd) "': " (file-err-text e) "\n")))
                    (sys-exit (if (eq? (file-err-sym e) (lit enoent)) 127 126))))))
        (sys-exit 125))))

(def cu-env
  (fn (_ argv stdin-thunk)
    (let ((z (%cu-env-zero argv () #f)))
      (let ((o (cu-opts "env" (rest z))))
        (let ((ops (Opts operands o)))
          (let ((dash? (if (pair? ops) (string=? (first ops) "-") #f)))
            (let ((clear? (if dash? #t (Opts on? o "-i")))
                  (drop (Opts values o "-u"))
                  (split (%cu-env-sets (if dash? (rest ops) ops) ())))
              (match
                ((null? (rest split))
                  (let ((env (%cu-env-apply
                               (filter (fn (_ e) (not (%cu-env-named? e drop)))
                                 (if clear? () (sys-environ)))
                               (first split))))
                    (do (if (first z) (cu-print-fields env 0) (cu-print-lines env))
                        0)))
                ((first z)
                  (do (file-write 2 "env: cannot specify --null (-0) with command\n")
                      125))
                (#t
                  (let ((pid (sys-fork)))
                    (if (= pid 0)
                      (%cu-env-child clear? drop (first split) (rest split))
                      (sys-wait pid))))))))))))

; printenv NAME...: the value of each that is set, a line apiece, and status 1
; where any is not; with no NAME, the whole environment, as env prints it
(def cu-printenv
  (fn (_ argv stdin-thunk)
    (def go
      (fn (self ns st)
        (if (null? ns) st
          (let ((v (sys-getenv (first ns))))
            (if (null? v) (self (rest ns) 1)
              (do (display (string-append v "\n")) (self (rest ns) st)))))))
    (if (null? argv) (cu-env argv stdin-thunk) (go argv 0))))

; sleep INTERVAL...: as long as they come to between them.  The first interval
; that is not one is said, as busybox says it, and nothing is slept: status 1.
(def cu-sleep
  (fn (_ argv stdin-thunk)
    (def us (map cu-sleep-us argv))
    (def bad
      (fn (self as xs)
        (match
          ((null? as) ())
          ((null? (first xs)) (first as))
          (#t (self (rest as) (rest xs))))))
    (def total
      (fn (self xs acc)
        (if (null? xs) acc (self (rest xs) (+ acc (first xs))))))
    (def b (bad argv us))
    (match
      ((null? argv) (cu-missing-operand "sleep" argv))
      ((not (null? b))
        (do (file-write 2 (%str-concat (list "sleep: invalid number '" b "'\n"))) 1))
      (#t (do (cu-sleep-for (total us 0)) 0)))))

; date: ISO-8601 UTC by default (a recorded divergence from the locale
; format), +%s for unix seconds
; date moved to lib/coreutils/date.x, which is where its strftime lives.

; which: the PATH walk; existence is the test (there is no access(X_OK)
; door -- the recorded divergence).  -a lists every directory that has
; the name, in PATH order, rather than stopping at the first.
(def cu-which
  (fn (_ argv stdin-thunk)
    (def o (cu-opts "which" argv))
    (def all? (Opts on? o "-a"))
    (def path (sys-getenv "PATH"))
    (def dirs (if (null? path) () (cu-split-byte path 58)))  ; :
    (def hits
      (fn (self ds name)
        (if (null? ds) ()
          (let ((cand (string-append (first ds)
                        (string-append "/" name))))
            (match
              ((not (file-exists? cand)) (self (rest ds) name))
              (all? (pair cand (self (rest ds) name)))
              (#t (list cand)))))))
    (def each
      (fn (self os st)
        (if (null? os) st
          (let ((found (hits dirs (first os))))
            (if (null? found)
              (self (rest os) 1)
              (do (cu-print-lines found)
                  (self (rest os) st)))))))
    (each (Opts operands o) 0)))

; xargs: stdin words append to the command (default echo); -n N batches.
; --- xargs -------------------------------------------------------------------
;
; -0 takes the items NUL-separated rather than on whitespace, which is what
; makes a name holding a space or a newline safe to pass on.  Its input is
; read as bytes (lib/coreutils/prims.x), since the one string the applet protocol hands
; over would stop at the first NUL.
;
; -p asks on /dev/tty before each command, whatever standard input is, the
; command and the question on standard error; the command runs when the answer's
; first letter is y or Y.  With no terminal to ask, the run ends there, 1.

; whether the next line typed at the terminal says yes, as busybox's
; bb_ask_y_confirmation reads one: its first character past blanks is y or Y
(def %cu-xargs-yes?
  (fn (_)
    (def tty (file-open-or-err file-open-read "/dev/tty"))
    (when (Err err? tty)
      (Err raise (lit xargs)
        (string-append "can't open '/dev/tty': " (file-err-text tty)) ()))
    (file-write 2 " ?...")
    (let go ((first-byte 0))
      (let ((b (let ((s (file-read-fd tty 1))) (if (= (byte-len s) 0) 10 (byte-at s 0)))))
        (match
          ((= b 10) (do (file-close tty) (= (| first-byte 32) #\y)))
          ((if (= first-byte 0) (not (if (= b 32) #t (= b 9))) #f) (go b))
          (#t (go first-byte)))))))

; Items up to the logical EOF marker (-E), which ends the input early.
(def %cu-xargs-until
  (fn (self ws marker)
    (if (null? ws) ()
      (if (string=? (first ws) marker) ()
        (pair (first ws) (self (rest ws) marker))))))

; Every occurrence of MARK in S replaced by VAL -- -I's substitution.
(def %cu-xargs-subst
  (fn (_ s mark val)
    (def n (byte-len mark))
    (def end (byte-len s))
    (def go
      (fn (self i start acc)
        (if (> (+ i n) end)
          (string-append acc (substring s start end))
          (if (string=? (substring s i (+ i n)) mark)
            (self (+ i n) (+ i n)
              (string-append acc
                (string-append (substring s start i) val)))
            (self (+ i 1) start acc)))))
    (if (= n 0) s (go 0 0 ""))))

; ONE BATCH: as many items as -n and -s allow, and never fewer than one.
; Taking zero would not shorten the line, it would loop forever.
(def %cu-xargs-batch
  (fn (_ cmd ws n maxs)
    (def base (byte-len (Str8 join " " cmd)))
    (def go
      (fn (self l k len acc)
        (if (null? l)
          (pair (reverse acc) ())
          (if (if (> n 0) (>= k n) #f)
            (pair (reverse acc) l)
            (let ((len2 (+ len (+ 1 (byte-len (first l))))))
              (if (if (> maxs 0) (if (> len2 maxs) (> k 0) #f) #f)
                (pair (reverse acc) l)
                (self (rest l) (+ k 1) len2 (pair (first l) acc))))))))
    (go ws 0 base ())))

(def %cu-xargs-loop
  (fn (self cmd ws n maxs run! st)
    (if (null? ws) st
      (let ((b (%cu-xargs-batch cmd ws n maxs)))
        (let ((st2 (run! (first b))))
          (self cmd (rest b) n maxs run! (if (> st2 st) st2 st)))))))

; -P N: up to N commands at once, busybox's xargs_exec.  POOL is
; ((LIVE) (WORST)): how many started commands are not yet waited for, and
; the worst status any waited-for one gave.  A command is started without
; a wait; when N are live, any one of them is waited for first.

; one live command waited for, whichever ends first
(def %cu-xargs-reap!
  (fn (_ pool)
    (def w (sys-wait-status (- 0 1)))
    (def st (if (= (rest w) 0) (first w) (+ 128 (rest w))))
    (def live (first pool))
    (def worst (first (rest pool)))
    (set-first! live (- (first live) 1))
    (if (> st (first worst)) (set-first! worst st) ())))

; ARGV started.  The child ends on any failure between fork and exec, as
; Proc run!'s does: 125 before exec, 127 when exec refuses.  Answers 0, or
; 126 when no process could be made.
(def %cu-xargs-start!
  (fn (_ pool par argv)
    (def live (first pool))
    (if (>= (first live) par) (%cu-xargs-reap! pool) ())
    (let ((pid (sys-fork)))
      (match
        ((= pid 0)
          (do (guard (e (sys-exit 125)) (sys-exec (first argv) (rest argv)))
              (sys-exit 127)))
        ((< pid 0) 126)
        (#t (do (set-first! live (+ (first live) 1)) 0))))))

; every live command waited for: the run's status with theirs folded in
(def %cu-xargs-drain
  (fn (self pool st)
    (if (> (first (first pool)) 0)
      (do (%cu-xargs-reap! pool) (self pool st))
      (let ((worst (first (first (rest pool)))))
        (if (> worst st) worst st)))))

; -I: one item per command, substituted INTO the arguments rather than
; appended after them, so nothing is added at the end.
(def %cu-xargs-each
  (fn (self cmd repl ws start! st)
    (if (null? ws) st
      (let ((argv (map (fn (_ a) (%cu-xargs-subst a repl (first ws))) cmd)))
        (let ((st2 (start! argv)))
          (self cmd repl (rest ws) start!
            (if (> st2 st) st2 st)))))))

(def cu-xargs
  (fn (_ argv stdin-thunk)
    ; -0 reads as a negative NUMBER to Opts before the declaration is
    ; consulted (x-lang#650, what ls's -1 works around).  Here that also
    ; ENDS the parse, since this row stops at its first operand, so a -a
    ; after it would never be read: the token is taken off the line
    ; first, and what is left parses as it should.
    (def zero? (cu-member-s? "-0" argv))
    (def o (cu-opts "xargs"
             (filter (fn (_ a) (not (string=? a "-0"))) argv)))
    (def cmd0 (Opts operands o))
    (def cmd (if (null? cmd0) (list "echo") cmd0))
    (def n (let ((v (Opts value o "-n"))) (if (null? v) 0 (cu-num-prefix v))))
    (def maxs (let ((v (Opts value o "-s"))) (if (null? v) 0 (cu-num-prefix v))))
    (def repl (Opts value o "-I"))
    (def eof (Opts value o "-E"))
    (def trace? (Opts on? o "-t"))
    (def ask? (Opts on? o "-p"))
    ; -P 0 is "run lots of them": 100, busybox's number (findutils/xargs.c)
    (def par
      (let ((v (Opts value o "-P")))
        (match
          ((null? v) 1)
          ((> (cu-num-prefix v) 0) (cu-num-prefix v))
          (#t 100))))
    (def pool (list (list 0) (list 0)))
    (def start!
      (fn (_ argv)
        ; -t and -p both show the command, on standard error
        (when (if ask? #t trace?)
          (file-write 2 (string-append (Str8 join " " argv) (if ask? "" "\n"))))
        (match
          ((if ask? (not (%cu-xargs-yes?)) #f) 0)
          ((= par 1) (proc-run argv))
          (#t (%cu-xargs-start! pool par argv)))))
    (def src (let ((a (Opts value o "-a"))) (if (null? a) () (list a))))
    ; -0 splits on the NUL and nothing else: a space or a newline inside an
    ; item is part of it, which is the whole reason for the flag.
    ; an -a file xargs cannot read is said, and nothing is run
    (def zread
      (if zero? (cu-delim-fields-said src stdin-thunk 0 (cu-says "xargs") #t)
        (pair () 0)))
    (def input
      (if (if zero? #t (null? src)) ()
        (cu-read-said (cu-says "xargs") (first src))))
    (def failed? (if (Err err? input) #t (> (rest zread) 0)))
    (def words0
      (match
        (zero? (first zread))
        (failed? ())
        (#t (let ((text (if (null? src) (stdin-thunk) input)))
              (cu-words-line (Str8 join " " (cu-lines text)))))))
    (def words (if (null? eof) words0 (%cu-xargs-until words0 eof)))
    (def run! (fn (_ ws) (start! (append cmd ws))))
    ; the worst status waited for so far; no terminal for -p is said, and
    ; nothing more is run
    (def st
      (guard (e (if (eq? (Err label e) (lit xargs))
                  (do (file-write 2 (%str-concat (list "xargs: " (e msg) "\n"))) 1)
                  (error e)))
        (match
          (failed? 1)
          ((null? words) (if (Opts on? o "-r") 0 (run! ())))
          ((not (null? repl)) (%cu-xargs-each cmd repl words start! 0))
          ((if (Opts on? o "-x")
                  (if (> maxs 0)
                    (> (+ (byte-len (Str8 join " " cmd))
                          (+ 1 (byte-len (first words)))) maxs)
                    #f)
                  #f)
            (do (file-write 2 "xargs: argument line too long\n") 1))
          (#t (%cu-xargs-loop cmd words n maxs run! 0)))))
    ; under -P the commands still live are waited for here
    (%cu-xargs-drain pool st)))

; test, [ and [[ moved to lib/coreutils/test.x, which parses the whole grammar.

(def cu-drop-last
  (fn (self l)
    (if (null? (rest l)) ()
      (pair (first l) (self (rest l))))))

(provide coreutils/sys2 cu-drop-last cu-env cu-false cu-printenv cu-sleep cu-true
  cu-which cu-xargs)
