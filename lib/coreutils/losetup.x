; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/losetup.x -- losetup: a file bound to a loop device
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; util-linux/losetup.c over libbb/loop.c.  LOOPDEV alone shows what it is
; bound to, the offset and the file's name as LOOP_GET_STATUS64 answers
; them; -a shows every bound /dev/loopN; -d unbinds; -c has the device
; read its file's size again; -f names the next free device, by
; /dev/loop-control where there is one and from /dev/loop0 up where not;
; and LOOPDEV FILE, or -f FILE, binds: LOOP_CONFIGURE, and on a kernel
; without it LOOP_SET_FD then LOOP_SET_STATUS64.  getopt32's rules are
; kept: two operands at most, and -d or -a after a letter it excludes is
; the usage, while before one it is not.  A failure is said as perror
; says it, under the name busybox gives, with errno as set_loop leaves
; it -- 0, and so no text, for a LOOPDEV that is no block device or is
; bound already.  Darwin has none of the requests; there each answers
; ENOTTY, and no /dev/loopN opens.

(module coreutils/losetup)

(import coreutils/cli cu-opts cu-usage)
(import coreutils/fsioctl cu-fs-ioctl cu-fs-ioctl-answer)
(import coreutils/inet inet-set! inet-zeros)
(import coreutils/prims byte-at byte-len cu-err-label cu-int->ptr cu-int->str cu-ptr->str cu-ptr-ref cu-ptr-set!
  cu-str->ptr cu-sweep-at cu-sweep-lines file-close file-write length libc-strerror reverse string-append
  string=?)
(import coreutils/readdir cu-stat-type)
(import coreutils/telnetd td-ptr->int)
(import coreutils/xatonum cu-ull->str cu-xatoull)

; <linux/loop.h>
(def %lo-set-fd 0x4C00)
(def %lo-clr-fd 0x4C01)
(def %lo-set-status64 0x4C04)
(def %lo-get-status64 0x4C05)
(def %lo-set-capacity 0x4C07)
(def %lo-configure 0x4C0A)
(def %lo-ctl-get-free 0x4C82)
; struct loop_info64, 232 bytes: lo_offset at 24, lo_flags at 52 and
; lo_file_name, LO_NAME_SIZE (64) bytes, at 56.  struct loop_config, 304
; bytes: the file's fd, then the info at 8
(def %lo-info-size 232)
(def %lo-config-size 304)
(def %lo-at-offset 24)
(def %lo-at-flags 52)
(def %lo-at-name 56)
(def %lo-name-size 64)
(def %lo-flag-partscan 8)

; losetup.c's MAX_LOOP_NUM
(def %lo-max 1023)

; ENXIO, EINVAL and EROFS, alike on Linux and Darwin (x/type/err.x)
(def %lo-enxio 6)
(def %lo-einval 22)
(def %lo-erofs 30)

(def %lo-usage (fn (_) (Err raise (lit losetup-usage) "" ())))

(def %lo-die
  (fn (_ msg)
    (do (file-write 2 (%str-concat (list "losetup: " msg "\n")))
        (Err raise (lit losetup) msg ()))))

; bb_simple_perror_msg_and_die: NAME and errno's text, or NAME alone
; where errno is 0
(def %lo-perror
  (fn (_ name errno)
    (%lo-die (if (= errno 0) name (%str-concat (list name ": " (libc-strerror errno)))))))

(def %lo-name (fn (_ n) (string-append "/dev/loop" (cu-int->str n))))

; the C string at AT in BUF, read as %s reads it: substring would ask the
; buffer its length, and stop at its first NUL
(def %lo-cstr
  (fn (_ buf at) (cu-ptr->str (cu-int->ptr (+ (td-ptr->int (cu-str->ptr buf)) at)))))

; query_loop: (TEXT), DEV's offset and file, or the errno of the open or
; of the request.  BUF holds the info
(def %lo-query
  (fn (_ dev buf)
    (def fd (File open dev (lit rdonly)))
    (if (< fd 0) (Err errno-of fd)
      (let ((e (cu-fs-ioctl fd %lo-get-status64 buf)))
        (file-close fd)
        (if (not (= e 0)) e
          (list (%str-concat (list (cu-ull->str (cu-ptr-ref (cu-str->ptr buf) %lo-at-offset 8)) " "
                                   (%lo-cstr buf %lo-at-name)))))))))

; get_free_loop: the number /dev/loop-control gives, -1 where it gives
; none, -2 where it does not open
(def %lo-get-free
  (fn (_)
    (def fd (File open "/dev/loop-control" (lit rdwr)))
    (if (< fd 0) -2
      (let ((n (cu-fs-ioctl-answer fd %lo-ctl-get-free ())))
        (file-close fd)
        n))))

; the next free /dev/loopN: the number given, or 0, then up past any that
; answers its status
(def %lo-free
  (fn (_)
    (def n (%lo-get-free))
    (when (= n -1) (%lo-die "no free loop devices"))
    (def buf (inet-zeros %lo-info-size))
    (let go ((n (if (< n 0) 0 n)))
      (when (> n %lo-max) (%lo-die "no free loop devices"))
      (if (pair? (%lo-query (%lo-name n) buf)) (go (+ n 1)) (%lo-name n)))))

; the info at BASE in BUF: FILE's name, cut to fit with its NUL as
; safe_strncpy cuts it, the offset and the flags
(def %lo-info!
  (fn (_ buf base file offset partscan?)
    (def p (cu-str->ptr buf))
    (def n (if (< (byte-len file) %lo-name-size) (byte-len file) (- %lo-name-size 1)))
    (let go ((i 0))
      (when (< i n)
        (cu-ptr-set! p (+ base (+ %lo-at-name i)) (byte-at file i) 1)
        (go (+ i 1))))
    (inet-set! buf (+ base %lo-at-offset) offset 8)
    (inet-set! buf (+ base %lo-at-flags) (if partscan? %lo-flag-partscan 0) 4)))

; set_loopdev_params: nil once LFD is bound to FFD, or the errno left.  A
; device that answers its status has a file already, and errno is still
; the 0 set_loop set before its stat
(def %lo-params
  (fn (_ lfd ffd file offset partscan?)
    (def e (cu-fs-ioctl lfd %lo-get-status64 (inet-zeros %lo-info-size)))
    (match
      ((= e 0) 0)
      ((not (= e %lo-enxio)) e)
      (#t
        (let ((config (inet-zeros %lo-config-size)))
          (inet-set! config 0 ffd 4)
          (%lo-info! config 8 file offset partscan?)
          (def ce (cu-fs-ioctl lfd %lo-configure config))
          (match
            ((= ce 0) ())
            ((not (= ce %lo-einval)) ce)
            ; a kernel before LOOP_CONFIGURE: the file, then its status
            (#t
              (let ((fe (cu-fs-ioctl lfd %lo-set-fd ffd)))
                (if (not (= fe 0)) fe
                  (let ((info (inet-zeros %lo-info-size)))
                    (%lo-info! info 0 file offset partscan?)
                    (def se (cu-fs-ioctl lfd %lo-set-status64 info))
                    (if (= se 0) ()
                      (do (cu-fs-ioctl lfd %lo-clr-fd 0) se))))))))))))

; set_loop with its device named: nil once DEV is bound to FILE, or the
; errno left.  FILE opens for writing unless RO?, and read-only where that
; fails; DEV opens the same way, read-only on EROFS
(def %lo-set
  (fn (_ dev file offset partscan? ro?)
    (def first-fd (File open file (if ro? (lit rdonly) (lit rdwr))))
    (def fell? (if (< first-fd 0) (not ro?) #f))
    (def ffd (if fell? (File open file (lit rdonly)) first-fd))
    (def mode (if (if ro? #t fell?) (lit rdonly) (lit rdwr)))
    (if (< ffd 0) (Err errno-of ffd)
      (let ((type (cu-stat-type dev)))
        (def e
          (match
            ((number? type) type)
            ((not (eq? type (lit block))) 0)
            (#t
              (let ((lfd1 (File open dev mode)))
                (def lfd (if (if (< lfd1 0) (= (Err errno-of lfd1) %lo-erofs) #f)
                           (File open dev (lit rdonly)) lfd1))
                (if (< lfd 0) (Err errno-of lfd)
                  (let ((pe (%lo-params lfd ffd file offset partscan?)))
                    (file-close lfd)
                    pe))))))
        (file-close ffd)
        e))))

; the option letters ARGV gives, in the order getopt meets them: -o takes
; its word's rest, or the next word
(def %lo-letters
  (fn (_ argv)
    (let go ((ws argv) (acc ()))
      (if (null? ws) (reverse acc)
        (let ((w (first ws)))
          (def n (byte-len w))
          (match
            ((string=? w "--") (reverse acc))
            ((if (< n 2) #t (not (= (byte-at w 0) 45))) (go (rest ws) acc))
            (#t
              (let word ((i 1) (acc acc))
                (match
                  ((>= i n) (go (rest ws) acc))
                  ((= (byte-at w i) 111)
                    (go (if (if (= (+ i 1) n) (pair? (rest ws)) #f) (rest (rest ws)) (rest ws))
                        (pair 111 acc)))
                  (#t (word (+ i 1) (pair (byte-at w i) acc))))))))))))

(def %lo-in?
  (fn (_ c cs)
    (let go ((cs cs))
      (match ((null? cs) #f) ((= (first cs) c) #t) (#t (go (rest cs)))))))

(def %lo-any?
  (fn (_ seen letters)
    (let go ((ls letters))
      (match
        ((null? ls) #f)
        ((%lo-in? (first ls) seen) #t)
        (#t (go (rest ls)))))))

; getopt32's "d--Pofar:a--Pofr": -d met after any of P o f a r, or -a
; after any of P o f r
(def %lo-clash?
  (fn (_ letters)
    (let go ((ls letters) (seen ()))
      (match
        ((null? ls) #f)
        ((if (= (first ls) 100) (%lo-any? seen (list 80 111 102 97 114))
           (if (= (first ls) 97) (%lo-any? seen (list 80 111 102 114)) #f))
          #t)
        (#t (go (rest ls) (pair (first ls) seen)))))))

(def %lo-show
  (fn (_ dev)
    (let ((q (%lo-query dev (inet-zeros %lo-info-size))))
      (if (number? q) (%lo-perror dev q)
        (do (file-write 1 (%str-concat (list dev ": " (first q) "\n"))) 0)))))

(def %lo-capacity
  (fn (_ dev)
    (def fd (File open dev (lit rdonly)))
    (when (< fd 0)
      (%lo-die (%str-concat (list "can't open '" dev "': " (libc-strerror (Err errno-of fd))))))
    (def e (cu-fs-ioctl fd %lo-set-capacity 0))
    (when (not (= e 0)) (%lo-die (string-append "LOOP_SET_CAPACITY: " (libc-strerror e))))
    (file-close fd)
    0))

; del_loop
(def %lo-delete
  (fn (_ dev)
    (def fd (File open dev (lit rdonly)))
    (when (< fd 0) (%lo-perror dev (Err errno-of fd)))
    (def e (cu-fs-ioctl fd %lo-clr-fd 0))
    (file-close fd)
    (if (= e 0) 0 (%lo-perror dev e))))

(def %lo-all
  (fn (_)
    (def buf (inet-zeros %lo-info-size))
    (let go ((n 0))
      (if (>= n %lo-max) 0
        (let ((dev (%lo-name n)))
          (def q (%lo-query dev buf))
          (when (pair? q) (file-write 1 (%str-concat (list dev ": " (first q) "\n"))))
          (cu-sweep-at n cu-sweep-lines)
          (go (+ n 1)))))))

; S as xatoull reads it; a word it refuses is said
(def %lo-number
  (fn (_ s)
    (let ((n (cu-xatoull s)))
      (if (Err err? n) (%lo-die (Err text n)) n))))

; -f alone names the free device; LOOPDEV FILE, or -f FILE, binds; the
; rest is the usage.  -o is read only once there is something to bind
(def %lo-bind
  (fn (_ o ops f? only-f?)
    (def free (if f? (%lo-free) ()))
    (match
      ((if only-f? (null? ops) #f) (do (file-write 1 (string-append free "\n")) 0))
      ((if (pair? ops) (if f? #t (pair? (rest ops))) #f)
        (let ((ofs (Opts value o "-o")))
          (def offset (if (null? ofs) 0 (%lo-number ofs)))
          (def file (if f? (first ops) (first (rest ops))))
          (def e (%lo-set (if f? free (first ops)) file offset (Opts on? o "-P") (Opts on? o "-r")))
          (if (null? e) 0 (%lo-perror file e))))
      (#t (%lo-usage)))))

(def %lo-run
  (fn (_ o argv)
    (def ops (Opts operands o))
    (when (if (%lo-clash? (%lo-letters argv)) #t (> (length ops) 2)) (%lo-usage))
    (def given
      (let go ((ls (list "-c" "-d" "-P" "-f" "-a" "-r")) (acc (if (null? (Opts value o "-o")) () (list "-o"))))
        (if (null? ls) acc (go (rest ls) (if (Opts on? o (first ls)) (pair (first ls) acc) acc)))))
    (def only? (fn (_ l) (if (pair? given) (if (null? (rest given)) (string=? (first given) l) #f) #f)))
    (match
      ((if (null? given) (if (pair? ops) (null? (rest ops)) #f) #f) (%lo-show (first ops)))
      ((if (only? "-c") (pair? ops) #f) (%lo-capacity (first ops)))
      ((if (only? "-d") (pair? ops) #f) (%lo-delete (first ops)))
      ((only? "-a") (%lo-all))
      (#t (%lo-bind o ops (Opts on? o "-f") (only? "-f"))))))

(def cu-losetup
  (fn (_ argv stdin-thunk)
    (let ((o (cu-opts "losetup" argv)))
      (guard (e (match
                  ((eq? (cu-err-label e) (lit losetup-usage)) (cu-usage "losetup"))
                  ((eq? (cu-err-label e) (lit losetup)) 1)
                  (#t (error e))))
        (%lo-run o argv)))))
