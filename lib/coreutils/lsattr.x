; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/lsattr.x -- lsattr: a file's ext2 attributes listed
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; e2fsprogs/lsattr.c: each FILE's flags by FS_IOC_GETFLAGS, a letter for
; each attribute it has and - for each it has not, or under -l their long
; names; -p puts the project ID before them and -v the version.  A
; directory FILE is listed by its entries unless -d, every entry readdir
; gives, . and .. among them, those starting with . only under -a; -R goes
; into each directory below.  A FILE that fails is said and passed over,
; and the status is 0.

(module coreutils/lsattr)

(import coreutils/cli cu-opts)
(import coreutils/fsioctl cu-fs-attr-bit cu-fs-attr-letter cu-fs-attr-name cu-fs-attrs
  cu-fs-getflags cu-fs-getversion cu-fs-getxattr cu-fs-ioctl)
(import coreutils/inet inet-zeros)
(import coreutils/prims byte-at byte-len cu-int->str cu-ptr-ref cu-str->ptr cu-sweep-steps
  cu-sweep-tick! file-close file-write filter libc-strerror map string-append string=?)
(import coreutils/readdir cu-concat-path cu-lstat-type cu-readdir)

(def %ls-warn
  (fn (_ msg) (file-write 2 (%str-concat (list "lsattr: " msg "\n")))))

(def %ls-spaces
  (fn (_ n) (let go ((k n) (acc "")) (if (> k 0) (go (- k 1) (string-append acc " ")) acc))))

; S in a field of W, at its right (%Wu) or its left (%-Ws)
(def %ls-right (fn (_ s w) (string-append (%ls-spaces (- w (byte-len s))) s)))
(def %ls-left (fn (_ s w) (string-append s (%ls-spaces (- w (byte-len s))))))

(def %ls-u32 (fn (_ buf at) (cu-ptr-ref (cu-str->ptr buf) at 4)))

(def %ls-has? (fn (_ flags a) (not (= (& flags (cu-fs-attr-bit a)) 0))))

; print_e2flags: a letter or - for each attribute
(def %ls-short
  (fn (_ flags)
    (%str-concat
      (map (fn (_ a) (if (%ls-has? flags a) (bytes->str (list (cu-fs-attr-letter a))) "-"))
        cu-fs-attrs))))

; print_e2flags_long: the long names, or --- for none
(def %ls-long
  (fn (_ flags)
    (let ((names (map cu-fs-attr-name (filter (fn (_ a) (%ls-has? flags a)) cu-fs-attrs))))
      (if (null? names) "---" (Str8 join ", " names)))))

; list_attributes: NAME's project ID, version and flags, as O asks
(def %ls-list
  (fn (_ name o)
    (def fd (File open name (list (lit rdonly) (lit nonblock) (lit noctty) (lit nofollow))))
    (if (< fd 0)
      (%ls-warn (%str-concat (list "can't open '" name "': " (libc-strerror (Err errno-of fd)))))
      (do
        (def fail
          (fn (_ e)
            (do (%ls-warn (%str-concat (list "reading " name ": " (libc-strerror e))))
                (file-close fd))))
        (def flags
          (fn (_)
            (let ((f (inet-zeros 8)))
              (let ((e (cu-fs-ioctl fd cu-fs-getflags f)))
                (if (not (= e 0)) (fail e)
                  (do (file-close fd)
                      (file-write 1
                        (if (Opts on? o "-l")
                          (%str-concat (list (%ls-left name 28) " " (%ls-long (%ls-u32 f 0)) "\n"))
                          (%str-concat (list (%ls-short (%ls-u32 f 0)) " " name "\n"))))))))))
        (def version
          (fn (_)
            (if (Opts on? o "-v")
              (let ((v (inet-zeros 8)))
                (let ((e (cu-fs-ioctl fd cu-fs-getversion v)))
                  (if (not (= e 0)) (fail e)
                    (do (file-write 1 (string-append (%ls-left (cu-int->str (%ls-u32 v 0)) 10) " "))
                        (flags)))))
              (flags))))
        (if (Opts on? o "-p")
          (let ((x (inet-zeros 28)))
            (let ((e (cu-fs-ioctl fd cu-fs-getxattr x)))
              (if (not (= e 0)) (fail e)
                (do (file-write 1 (string-append (%ls-right (cu-int->str (%ls-u32 x 12)) 5) " "))
                    (version)))))
          (version))))))

(def %ls-listable?
  (fn (_ type) (if (eq? type (lit file)) #t (if (eq? type (lit link)) #t (eq? type (lit dir))))))

; iterate_on_dir with lsattr_dir_proc: each entry of DIR
(def %ls-walk
  (fn (self dir o)
    (map (fn (_ n)
           (do (cu-sweep-tick! cu-sweep-steps)
               (def path (cu-concat-path dir n))
               (def type (cu-lstat-type path))
               (if (number? type)
                 (%ls-warn (%str-concat (list "can't stat '" path "': " (libc-strerror type))))
                 (when (if (= (byte-at n 0) #\.) (Opts on? o "-a") #t)
                   (do (when (%ls-listable? type) (%ls-list path o))
                       (when (if (eq? type (lit dir))
                               (if (Opts on? o "-R") (not (if (string=? n ".") #t (string=? n ".."))) #f)
                               #f)
                         (do (file-write 1 (%str-concat (list "\n" path ":\n")))
                             (self path o)
                             (file-write 1 "\n"))))))))
      (cu-readdir dir))))

; lsattr_args: NAME, or what it holds when a directory and not -d
(def %ls-args
  (fn (_ name o)
    (def type (cu-lstat-type name))
    (match
      ((number? type) (%ls-warn (%str-concat (list "can't stat '" name "': " (libc-strerror type)))))
      ((if (eq? type (lit dir)) (not (Opts on? o "-d")) #f) (%ls-walk name o))
      (#t (%ls-list name o)))))

(def cu-lsattr
  (fn (_ argv stdin-thunk)
    (let ((o (cu-opts "lsattr" argv)))
      (def ops (Opts operands o))
      (map (fn (_ name) (%ls-args name o)) (if (null? ops) (list ".") ops))
      0)))
