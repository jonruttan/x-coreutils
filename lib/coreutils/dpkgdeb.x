; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/dpkgdeb.x -- dpkg-deb
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; busybox's dpkg-deb (archival/dpkg_deb.c), with FEATURE_SEAMLESS_GZ, BZ2,
; LZMA and XZ on and FEATURE_AR_LONG_FILENAMES off, as defconfig builds it.
; A .deb is an ar archive: debian-binary, then control.tar and data.tar, each
; as it is or through gzip, bzip2, lzma or xz, as the extension says.
;
; -c lists the data's files as tar -tv lists them, -f writes ./control, -e
; makes the control files in DIR (./DEBIAN where there is none), -x makes
; the data's files in DIR, and -X names each as it is made.  With no letter
; the data is read through and nothing is shown.  DIR is made if it can be
; and the run goes there.  Files are made as the sub-archive's flags leave
; them: no leading directory, no old file removed, no time restored, the
; owner and permissions given.
;
; A member taken is read from where its data starts, as get_header_ar reads
; it from the shared descriptor.  One as it is is read as tar, and the next
; header is looked for after it.  A compressed one is unpacked by a child,
; which reports its own errors; the descriptor is then the child's pipe,
; read to its end, so the run takes no more members.

(module coreutils/dpkgdeb)

(import coreutils/ar ar-header ar-magic! ar-state)
(import coreutils/cli cu-opts cu-usage)
(import coreutils/gzip gz-unpacked-pieces)
(import coreutils/prims byte-at byte-len cu-err-label file-close file-err-text file-open-or-err
  file-open-read file-seek file-write filter length string-append string=? substring sys-getcwd
  vec-ref)
(import coreutils/tar tar-mkdir tar-reader tar-resolve! tar-rest tar-skip! tar-sub-read tar-why)
(import coreutils/text cu-fd-chunks)

; the run ends: MSG said under dpkg-deb's name, and the status 1
(def %db-die (fn (_ msg) (Err raise (lit dpkg-deb) (string-append "dpkg-deb: " msg) ())))

; THUNK's status, or 1 where it ended the run, its message said
(def %db-guarded
  (fn (_ thunk)
    (guard (e (if (pair? (filter (fn (_ l) (eq? (cu-err-label e) l))
                           (list (lit dpkg-deb) (lit ar) (lit tar) (lit gzip) (lit gzip-end))))
                (do (file-write 2 (string-append (e msg) "\n")) 1)
                (error e)))
      (thunk))))

; the members each reading takes
(def %db-data (list "data.tar" "data.tar.gz" "data.tar.bz2" "data.tar.lzma" "data.tar.xz"))
(def %db-control (list "control.tar" "control.tar.gz" "control.tar.bz2" "control.tar.lzma"
                       "control.tar.xz"))

; how a member named NAME is read, as filter_accept_list_reassign picks it
; from the extension: tar as it is, or gzip.x's form
(def %db-form
  (fn (_ name)
    (def dot (fn (self i) (if (< i 0) -1 (if (= (byte-at name i) #\.) i (self (- i 1))))))
    (def ext (let ((d (dot (- (byte-len name) 1)))) (substring name (+ d 1) (byte-len name))))
    (match
      ((string=? ext "tar") (lit tar))
      ((string=? ext "gz") (lit gz))
      ((string=? ext "bz2") (lit bz2))
      ((string=? ext "lzma") (lit lzma))
      (#t (lit xz)))))

; SRC read to its end
(def %db-drain
  (fn (self src)
    (let ((p (src)))
      (if (if (Err err? p) #t (= (rest p) 0)) () (self src)))))

; The members of FILE's archive on FD, read as dpkg's and dpkg-deb's
; sub-archives are read and said under NAME: those in TAKE handed to READ as
; tar's pieces, the rest passed over.
(def deb-members
  (fn (_ name fd file take read)
    (def st (ar-state name #f))
    (def go
      (fn (self rd base)
        (let ((m (ar-header rd st)))
          (if (null? m) ()
            (let ((member (vec-ref m 0)) (size (vec-ref m 4)))
              (match
                ((not (pair? (filter (fn (_ n) (string=? n member)) take)))
                  (do (tar-skip! rd size) (self rd base)))
                ((eq? (%db-form member) (lit tar))
                  (let ((end (+ base (+ (vec-ref rd 3) size))))
                    (do (read (tar-rest rd))
                        (if (< (file-seek fd end) 0) ()
                          (self (tar-reader (cu-fd-chunks fd file)) end)))))
                (#t
                  (let ((src (gz-unpacked-pieces name (tar-rest rd) (%db-form member))))
                    (guard (e (do (src (lit close)) (error e)))
                      (do (read src)
                          (%db-drain src)
                          (src (lit close))))))))))))
    (let ((rd (tar-reader (cu-fd-chunks fd file))))
      (do (ar-magic! rd) (go rd 0)))))

; FILE's archive read as the run asks, in DIR where it names one
(def %db-unpack
  (fn (_ file dir take action verbose names)
    (def fd
      (if (string=? file "-") 0
        (let ((f (file-open-or-err file-open-read file)))
          (if (Err err? f)
            (%db-die (%str-concat (list "can't open '" file "': " (file-err-text f))))
            f))))
    (def home (sys-getcwd))
    (do (tar-resolve!)
        (if (null? dir) ()
          (do (tar-mkdir dir 511)
              (if (< (Sys chdir dir) 0)
                (%db-die (%str-concat (list "can't change directory to '" dir "': "
                                            (tar-why (lit chdir) dir))))
                ())))
        (guard (e (do (Sys chdir home) (error e)))
          (deb-members "dpkg-deb" fd file take
            (fn (_ src) (tar-sub-read "dpkg-deb" action verbose names src))))
        (Sys chdir home)
        (if (= fd 0) () (file-close fd))
        0)))

; dpkg-deb [-cefxX] FILE [DIR]
(def cu-dpkg-deb
  (fn (_ argv stdin-thunk)
    (%db-guarded
      (fn (_)
        (let ((o (cu-opts "dpkg-deb" argv)))
          (let ((on (fn (_ f) (Opts on? o f)))
                (ops (Opts operands o)))
            (let ((file (if (null? ops) () (first ops)))
                  (dir (if (< (length ops) 2) () (first (rest ops)))))
              (match
                ((null? ops) (cu-usage "dpkg-deb"))
                ((> (length ops) 2) (cu-usage "dpkg-deb"))
                ((> (length (filter on (list "-c" "-e" "-f" "-X" "-x"))) 1) (cu-usage "dpkg-deb"))
                ((on "-c")
                  (if (null? dir) (%db-unpack file () %db-data (lit list) 2 ()) (cu-usage "dpkg-deb")))
                ((on "-f")
                  (if (null? dir) (%db-unpack file () %db-control (lit stdout) 0 (list "./control"))
                    (cu-usage "dpkg-deb")))
                ((on "-e")
                  (%db-unpack file (if (null? dir) "./DEBIAN" dir) %db-control (lit extract) 0 ()))
                ((on "-X")
                  (if (null? dir) (cu-usage "dpkg-deb") (%db-unpack file dir %db-data (lit extract) 1 ())))
                ((on "-x")
                  (if (null? dir) (cu-usage "dpkg-deb") (%db-unpack file dir %db-data (lit extract) 0 ())))
                (#t (%db-unpack file dir %db-data (lit list) 0 ()))))))))))

(provide coreutils/dpkgdeb cu-dpkg-deb deb-members)
