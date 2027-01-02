; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/fs2.x -- the busybox expansion, filesystem half
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; touch ls pwd mv rmdir install mktemp cmp.

; touch: utimes(2) on a path that exists, an empty file when it does not. It
; bumps the stamp through the door x-lang PR #607 opened, rather than rewriting
; the bytes.
; touch: every operand gets the time asked for, created first unless -c.  That
; time is now; or -d's date, read the way date reads one (so as UTC, the
; timezone divergence lib/coreutils/date.x records); or -t's [[CC]YY]MMDDhhmm[.ss]; or the
; two times of -r's file.  -t names a time of its own, so it conflicts with
; -d and with -r.  -r with -d takes -d's time: only an absolute -d is read
; here, and an absolute date has no base to be relative to.

; -t's stamp as unix seconds, or nil when it does not read as one.  Two year
; digits pivot at 69 as POSIX has it (69-99 are 19xx, 00-68 20xx), no year
; means this one, and every field must name a real moment: February 30th is
; refused, and a second of 60 is taken and rolls into the next minute.
(module coreutils/fs2)

(import coreutils/cli cu-missing-file-operand cu-opts cu-usage)
(import coreutils/date cu-date-moment cu-date-of cu-date-today)
(import coreutils/perm cu-basename-of cu-octal->int cu-realpath-of)
(import coreutils/prims append byte-at byte-len cu-dirname-of cu-int->str cu-last
  cu-max-status cu-member-s? cu-nth cu-stat-get cu-sweep! cu-sweep-bytes
  date-now-unix file-chmod file-chown file-close file-copy file-dir?
  file-exists? file-mkdir file-open-excl file-set-times file-stat-full
  file-utimes file-write file-write-all filter integer->char length
  list->string map proc-run rng-int rng-make string-append string=? substring
  sys-getcwd sys-getenv)
(import coreutils/sys2 cu-drop-last)
(import coreutils/text cu-first-unopened cu-num-prefix cu-pad-left cu-pieces-past
  cu-say cu-says cu-with-sources)
(import coreutils/text2 cu-oct->str)

(import x/type/path Path)

(def %cu-touch-stamp
  (fn (_ s)
    (def end (byte-len s))
    (def digits?
      (fn (_ from to)
        (let ((go (fn (self i) (if (>= i to) #t (if (Char numeric? (byte-at s i)) (self (+ i 1)) #f)))))
          (if (< from to) (go from) #f))))
    (def num
      (fn (_ from to)
        (let ((go (fn (self i n)
                    (if (>= i to) n (self (+ i 1) (+ (* n 10) (- (byte-at s i) 48)))))))
          (go from 0))))
    (def dot
      (let ((go (fn (self i) (match ((>= i end) end) ((= (byte-at s i) 46) i) (#t (self (+ i 1)))))))
        (go 0)))
    (def structural?
      (match
        ((not (digits? 0 dot)) #f)
        ((not (match ((= dot 8) #t) ((= dot 10) #t) (#t (= dot 12)))) #f)
        ((= dot end) #t)
        (#t (if (= (- end dot) 3) (digits? (+ dot 1) end) #f))))
    (if (not structural?) ()
      (let ((lead (- dot 8)))
        (def year
          (match
            ((= lead 4) (num 0 4))
            ((= lead 2) (let ((yy (num 0 2))) (if (>= yy 69) (+ 1900 yy) (+ 2000 yy))))
            (#t (Assoc get (lit year) (cu-date-today #f)))))
        (def month (num lead (+ lead 2)))
        (def day (num (+ lead 2) (+ lead 4)))
        (def hour (num (+ lead 4) (+ lead 6)))
        (def minute (num (+ lead 6) (+ lead 8)))
        (def second (if (= dot end) 0 (num (+ dot 1) end)))
        (cu-date-moment year month day hour minute second 60 #f)))))

(def cu-touch
  (fn (_ argv stdin-thunk)
    (def o (cu-opts "touch" argv))
    (def c? (Opts on? o "-c"))
    (def ops (Opts operands o))
    (def rfile (Opts value o "-r"))
    (def dspec (Opts value o "-d"))
    (def tspec (Opts value o "-t"))
    (def ref-st (if (null? rfile) () (file-stat-full rfile)))
    (def dsecs (if (null? dspec) () (cu-date-of dspec () #f)))
    (def tsecs (if (null? tspec) () (%cu-touch-stamp tspec)))
    (def refused
      (match
        ((if (null? tspec) #f (if (null? dspec) (not (null? rfile)) #t))
          "touch: cannot specify times from more than one source\n")
        ((if (null? rfile) #f (null? ref-st))
          (%str-concat
            (list "touch: failed to get attributes of '" rfile "': "
                  (if (file-exists? rfile) "Permission denied" "No such file or directory")
                  "\n")))
        ((if (null? dspec) #f (null? dsecs))
          (%str-concat (list "touch: invalid date format '" dspec "'\n")))
        ((if (null? tspec) #f (null? tsecs))
          (%str-concat (list "touch: invalid date format '" tspec "'\n")))
        (#t ())))
    ; (ATIME . MTIME), or nil for the clock
    (def times
      (match
        ((not (null? dsecs)) (pair dsecs dsecs))
        ((not (null? tsecs)) (pair tsecs tsecs))
        ((not (null? ref-st))
          (pair (cu-stat-get ref-st (lit atime)) (cu-stat-get ref-st (lit mtime))))
        (#t ())))
    (def stamp
      (fn (_ path)
        (if (null? times) (do (file-utimes path) 0)
          (if (< (file-set-times path (first times) (rest times)) 0)
            (do (file-write 2 (%str-concat (list "touch: setting times of '" path "' failed\n")))
                1)
            0))))
    (def go
      (fn (self os st)
        (if (null? os) st
          (let ((path (first os)))
            (match
              ((file-exists? path) (self (rest os) (cu-max-status st (stamp path))))
              (c? (self (rest os) st))
              (#t (do (file-write-all path "")
                      (self (rest os)
                        (cu-max-status st (if (null? times) 0 (stamp path)))))))))))
    (match
      ((not (null? refused)) (do (file-write 2 refused) 1))
      ((null? ops) (do (file-write 2 "touch: missing operand\n") 1))
      (#t (go ops 0)))))

; ls lives in lib/coreutils/ls.x: the busybox option set is a module's worth.

; pwd: the physical directory, as getcwd has it, by default and under -P.
; -L answers $PWD when that still names the working directory -- the path
; a shell reached it by, links unresolved -- and the physical one when it
; does not.  busybox defaults to -L; the physical default here is GNU's,
; and what this applet always printed.
(def cu-pwd
  (fn (_ argv stdin-thunk)
    (def o (cu-opts "pwd" argv))
    (def here (sys-getcwd))
    (def shown
      (let ((p (sys-getenv "PWD")))
        (match
          ((not (Opts on? o "-L")) here)
          ((null? p) here)
          ((= (byte-len p) 0) here)
          ((not (= (byte-at p 0) 47)) here)
          ((string=? (cu-realpath-of p) here) p)
          (#t here))))
    ; an operand is said and passed over, as GNU's pwd does
    (do (if (null? (Opts operands o)) ()
          (file-write 2 "pwd: ignoring non-option arguments\n"))
        (display (string-append shown "\n"))
        0)))

; mv moved to lib/coreutils/fs.x with busybox's option set (-f -i -n -T).

; rmdir moved to lib/coreutils/fs.x, which gives it -p.

; install: -d makes directories; otherwise it copies, with -D creating
; the destination's parents, -m the mode, -o/-g the ownership, -p the
; timestamps, and -t naming a directory to install into.  -s runs PATH's
; strip over each copy before its mode is set, with busybox's -p, which
; keeps the dates; Apple's strip has no -p.
(def %cu-install-strip
  (fn (_ target)
    (if (= (proc-run (if os-darwin? (list "strip" target) (list "strip" "-p" target))) 0) 0
      ; busybox says this of any failure, a strip that ran and refused too
      (do (file-write 2 "install: strip: No such file or directory\n") 1))))

(def cu-install
  (fn (_ argv stdin-thunk)
    (def o (cu-opts "install" argv))
    (def ops (Opts operands o))
    (def mode (let ((m (Opts value o "-m")))
                (if (null? m) () (cu-octal->int m))))
    (def owner (Opts value o "-o"))
    (def group (Opts value o "-g"))
    (def into (Opts value o "-t"))
    (def strip? (Opts on? o "-s"))
    (def finish!
      (fn (_ target src)
        (do (if (null? mode) () (file-chmod target mode))
            (if (if (null? owner) (null? group) #f) ()
              (file-chown target
                (if (null? owner) (- 0 1) (cu-num-prefix owner))
                (if (null? group) (- 0 1) (cu-num-prefix group))))
            (if (Opts on? o "-p") (file-utimes target) ()))))
    (match
      ((if strip? (Opts on? o "-d") #f) (cu-usage "install"))
      ((Opts on? o "-d")
        (let ((go (fn (self ds)
                    (if (null? ds) 0
                      (do (cu-mkdir-p! (first ds))
                          (finish! (first ds) ())
                          (self (rest ds)))))))
          (go ops)))
      (#t (let ((dst (if (null? into)
                   (if (null? ops) () (cu-last ops))
                   into)))
        (def srcs (if (null? into)
                    (if (null? ops) () (cu-drop-last ops))
                    ops))
        (if (null? srcs)
          (cu-missing-file-operand "install" ops)
          (let ((go (fn (self ss st)
                      (if (null? ss) st
                        (let ((target
                                (if (file-dir? dst)
                                  (Path join dst (cu-base-of (first ss)))
                                  dst)))
                          (do (if (Opts on? o "-D")
                                (cu-mkdir-p! (cu-dirname-of target)) ())
                              (file-copy (first ss) target)
                              (def st2 (if strip? (%cu-install-strip target) 0))
                              (finish! target (first ss))
                              (self (rest ss) (cu-max-status st st2))))))))
            (go srcs 0))))))))

(def cu-base-of
  (fn (_ p)
    (def slash
      (let ((go (fn (self i last)
                  (if (>= i (byte-len p)) last
                    (self (+ i 1) (if (= (byte-at p i) 47) i last))))))
        (go 0 (- 0 1))))
    (if (< slash 0) p (substring p (+ slash 1) (byte-len p)))))

; shared with mkdir -p
(def cu-mkdir-p!
  (fn (_ path)
    (def end (byte-len path))
    (def go
      (fn (self i)
        (if (>= i end)
          (if (file-exists? path) () (file-mkdir path))
          (if (if (= (byte-at path i) 47) (> i 0) #f)
            (do (let ((pre (substring path 0 i)))
                  (if (file-exists? pre) () (file-mkdir pre)))
                (self (+ i 1)))
            (self (+ i 1))))))
    (go 0)))

; mktemp: TEMPLATE with trailing Xs (default /tmp/tmp.XXXXXX), O_EXCL
; loop, alnum from the PRNG seeded by the clock
; -d makes a directory, -p DIR / -t place the template under a
; directory, -u prints a name without creating it, -q keeps quiet
;
; One TEMPLATE at most; a second is refused in GNU's words.
(def cu-mktemp
  (fn (_ argv stdin-thunk)
    (def o (cu-opts "mktemp" argv))
    (if (> (length (Opts operands o)) 1)
      (do (file-write 2 "mktemp: too many templates\n") 1)
      (%cu-mktemp-run o))))

(def %cu-mktemp-run
  (fn (_ o)
    (def ops (Opts operands o))
    (def dir? (Opts on? o "-d"))
    (def dry? (Opts on? o "-u"))
    (def quiet? (Opts on? o "-q"))
    (def base (if (null? ops) "tmp.XXXXXX" (first ops)))
    (def into
      (let ((p (Opts value o "-p")))
        (if (not (null? p)) p
          (if (Opts on? o "-t")
            (let ((e (sys-getenv "TMPDIR"))) (if (null? e) "/tmp" e))
            ()))))
    (def template
      (if (null? into) (if (null? ops) "/tmp/tmp.XXXXXX" base)
        (Path join into (cu-basename-of base))))
    (def end (byte-len template))
    (def xs
      (let ((go (fn (self i)
                  (if (<= i 0) 0
                    (if (= (byte-at template (- i 1)) 88)   ; X
                      (+ 1 (self (- i 1)))
                      0)))))
        (go end)))
    (if (= xs 0)
      (do (if quiet? () (file-write 2 "mktemp: template needs trailing Xs\n")) 1)
      (let ((stem (substring template 0 (- end xs))))
        (def rng (rng-make (date-now-unix)))
        (def alnum
          (fn (_ k)
            (if (< k 10) (+ 48 k)
              (if (< k 36) (+ 87 (- k 10)) (+ 29 k)))))
        (def try
          (fn (self n)
            (if (= n 0)
              (do (if quiet? () (file-write 2 "mktemp: exhausted attempts\n")) 1)
              (let ((suffix
                      (let ((go (fn (self2 k acc)
                                  (if (= k 0) (list->string acc)
                                    (self2 (- k 1)
                                      (pair (integer->char
                                              (alnum (rng-int rng 62)))
                                        acc))))))
                        (go xs ()))))
                (def path (string-append stem suffix))
                (if dry?
                  (do (display (string-append path "\n")) 0)
                  (if dir?
                    (if (file-exists? path) (self (- n 1))
                      (do (file-mkdir path)
                          (display (string-append path "\n")) 0))
                    (let ((fd (file-open-excl path)))
                      (if (if (number? fd) (>= fd 0) #f)
                        (do (file-close fd)
                            (display (string-append path "\n"))
                            0)
                        (self (- n 1))))))))))
        (try 16)))))

; cmp: first differing byte, 1-based, with its line; -s is silent
; -l lists every differing byte and keeps going; without it cmp stops at the
; first difference and names where it was. -n bounds how far either is read.
;
; As busybox's: FILE1 [FILE2 [SKIP1 [SKIP2]]], FILE2 standard input when it is
; not given, and the skips bytes to pass in each before comparing, from where
; the offsets and lines then count.  No operand, or more than four, is the
; usage line and 1; so is a count -n or a skip that is not a number.
(def cu-cmp
  (fn (_ argv stdin-thunk)
    (def o (cu-opts "cmp" argv))
    (def ops (Opts operands o))
    (def n (length ops))
    (def numbers
      (map (fn (_ s) (pair s (%cu-kmg-number s)))
        (append (if (> n 2) (rest (rest ops)) ())
          (let ((v (Opts value o "-n"))) (if (null? v) () (list v))))))
    (def bad (filter (fn (_ e) (null? (rest e))) numbers))
    (match
      ((if (= n 0) #t (> n 4))
        (do (file-write 2
              "Usage: cmp [-l|s] [-n NUM] FILE1 [FILE2 [SKIP1 [SKIP2]]]\n")
            1))
      ((not (null? bad))
        (do (file-write 2
              (%str-concat (list "cmp: invalid number '" (first (first bad)) "'\n")))
            1))
      (#t (%cu-cmp-run o stdin-thunk)))))

; A count as busybox reads one: decimal digits, then nothing or one of the
; suffixes k K kiB KiB (1024), m M miB MiB, g G giB GiB -- or nil
(def %cu-kmg-number
  (fn (_ s)
    (def end (byte-len s))
    (def digits
      (fn (self i acc)
        (if (if (< i end) (if (>= (byte-at s i) 48) (<= (byte-at s i) 57) #f) #f)
          (self (+ i 1) (+ (* acc 10) (- (byte-at s i) 48)))
          (pair i acc))))
    (def d (digits 0 0))
    (def tail (substring s (first d) end))
    (def scale
      (match
        ((string=? tail "") 1)
        ((cu-member-s? tail (list "k" "K" "kiB" "KiB")) 1024)
        ((cu-member-s? tail (list "m" "M" "miB" "MiB")) 1048576)
        ((cu-member-s? tail (list "g" "G" "giB" "GiB")) 1073741824)
        (#t ())))
    (if (if (> (first d) 0) (not (null? scale)) #f) (* (rest d) scale) ())))

(def %cu-cmp-run
  (fn (_ o stdin-thunk)
    (def s? (Opts on? o "-s"))
    (def given (Opts operands o))
    (def ops (list (first given) (if (null? (rest given)) "-" (first (rest given)))))
    (def skip
      (fn (_ k)
        (if (> (length given) k) (%cu-kmg-number (cu-nth k given)) 0)))
    (def says (if s? (fn (_ name err) ()) (cu-says "cmp")))
    (def cap
      (let ((v (Opts value o "-n")))
        (if (null? v) (- 0 1) (%cu-kmg-number v))))
    ; both files are opened before either is read, and the first that fails
    ; is said -- except under -s, which says nothing at all -- and is cmp's
    ; trouble, status 2; then they are read a piece at a time, together.
    ; Standard input named twice is the same bytes, and nothing is read.
    (match
      ((if (string=? (first ops) "-") (string=? (first (rest ops)) "-") #f) 0)
      ((Err err? (cu-first-unopened ops says)) 2)
      (#t
        (cu-with-sources ops stdin-thunk says 2
          (fn (_ a b)
            (cu-cmp-walk (cu-pieces-past a (skip 2)) (cu-pieces-past b (skip 3))
              ops (pair "" 0) (pair "" 0) cap (Opts on? o "-l") s? says)))))))

; The bytes of the piece sources A and B compared in turn, from the runs RA
; and RB each has read already, as far as CAP where it is not below 0.
; Answers 0 where they hold the same bytes, 1 where they differ or one ends
; first, and 2 where a read fails, said by SAYS.  The first difference stops
; the walk and is named, with its line, on standard output; under LIST? every
; difference is put out instead -- its offset and both bytes in octal, as
; the system's cmp puts them -- and the walk goes on.  QUIET? says nothing,
; not even which input ended first.  The pieces of the two need not line up:
; each keeps its own run and its place in it.
(def cu-cmp-walk
  (fn (_ a b names ra rb cap list? quiet? says)
    (def name-a (first names))
    (def name-b (first (rest names)))
    (def ended
      (fn (_ name)
        (do (if quiet? ()
              (file-write 2 (%str-concat (list "cmp: EOF on " name "\n"))))
            1)))
    (def failed (fn (_ name err) (do (cu-say says name err) 2)))
    (def least (fn (_ x y) (if (< x y) x y)))
    ; the next run of A where RA is used up: back to WALK, or the end of both,
    ; or of A alone.  The walk is handed in, as it is to %cu-cmp-over, since
    ; it is defined after the steps it takes.
    (def next-a
      (fn (_ walk ib rb off line st)
        (let ((p (a)))
          (match
            ((Err err? p) (failed name-a p))
            ((> (rest p) 0) (walk p 0 rb ib off line st))
            ((< ib (rest rb)) (ended name-a))
            (#t (let ((q (b)))
                  (match
                    ((Err err? q) (failed name-b q))
                    ((> (rest q) 0) (ended name-a))
                    (#t st))))))))
    (def next-b
      (fn (_ walk ra ia off line st)
        (let ((q (b)))
          (match
            ((Err err? q) (failed name-b q))
            ((> (rest q) 0) (walk ra ia q 0 off line st))
            (#t (ended name-b))))))
    (def go
      (fn (self ra ia rb ib off line st)
        (match
          ((if (>= cap 0) (>= off cap) #f) st)
          ((>= ia (rest ra)) (next-a self ib rb off line st))
          ((>= ib (rest rb)) (next-b self ra ia off line st))
          (#t (%cu-cmp-over self names list? quiet? ra ia rb ib
                (least (least (- (rest ra) ia) (- (rest rb) ib))
                  (if (>= cap 0) (- cap off) (rest ra)))
                off line st)))))
    (go ra 0 rb 0 0 1 0)))

; The N bytes the runs RA and RB hold from IA and IB compared, from the
; offset OFF and the line LINE: the walk GO taken up past them, or its
; status where the first difference ends it, as it does but under LIST?.
(def %cu-cmp-over
  (fn (_ go names list? quiet? ra ia rb ib n off line st)
    (def step
      (fn (self k line st)
        (if (>= k n) (go ra (+ ia n) rb (+ ib n) (+ off n) line st)
          (let ((x (byte-at (first ra) (+ ia k)))
                (y (byte-at (first rb) (+ ib k)))
                (at (+ off k)))
            (do (if (= (& at cu-sweep-bytes) 0) (cu-sweep! at) ())
                (match
                  ((= x y) (self (+ k 1) (if (= x 10) (+ line 1) line) st))
                  (list?
                    (do (if quiet? () (display (%cu-cmp-listed (+ at 1) x y)))
                        (self (+ k 1) line 1)))
                  (#t
                    (do (if quiet? ()
                          (display (%cu-cmp-differ names (+ at 1) line)))
                        1))))))))
    (step 0 line st)))

; the line that names the first difference: the two names, and the offset
; and the line it is at
(def %cu-cmp-differ
  (fn (_ names at line)
    (%str-concat
      (list (first names) " " (first (rest names)) " differ: byte "
            (cu-int->str at) ", line " (cu-int->str line) "\n"))))

; a line of -l: the offset, and the two bytes in octal, three wide
(def %cu-cmp-listed
  (fn (_ off x y)
    (%str-concat
      (list (cu-int->str off) " "
            (cu-pad-left (cu-oct->str x) 3) " "
            (cu-pad-left (cu-oct->str y) 3) "\n"))))

(provide coreutils/fs2 cu-base-of cu-cmp cu-cmp-walk cu-install cu-mkdir-p! cu-mktemp
  cu-pwd cu-touch)
