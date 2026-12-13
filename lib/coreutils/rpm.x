; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/rpm.x -- rpm -qp and rpm2cpio
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; busybox's rpm and rpm2cpio (archival/rpm.c).  An rpm file is 96 bytes of
; lead, then two headers: the signature, its store padded to 8 bytes, and the
; main one, then the payload, a compressed cpio archive.  A header is 16
; bytes (its magic 8e ad e8 01, four reserved, the count of its entries and
; the size of its store), then its entries, 16 bytes each (a tag, a type, an
; offset into the store and a count), then the store.
;
; rpm -qp names each package, -qpi says what its header holds, -qpl lists
; its files, -qpd its documentation and -qpc its configuration files.
; rpm2cpio writes the payload decompressed: gzip, bzip2 or xz as their
; magic tells them, or lzma where the header's payload compressor says so.
;
; The tags are looked up as rpm_gettags leaves them: the signature's, each
; less 743, then the main header's, searched as musl's bsearch searches, so
; a tag the joined list hides is missing here as it is there.

(module coreutils/rpm)

(import coreutils/cli cu-usage)
(import coreutils/date cu-date-fmt cu-date-split)
(import coreutils/cpio cp-rpm-extract)
(import coreutils/gzip gz-unpack-to gz-unpacked-pieces)
(import coreutils/prims bit-and bit-or byte-at byte-len char->integer cu-err-label
  cu-int->str cu-stat-get cu/ file-chmod file-chown file-close file-copy
  file-err-text file-lstat-full file-open-or-err file-open-read file-seek
  file-set-times file-unlink file-write filter length map reverse set-first!
  str-make-raw string-append string=? sys-getgid sys-getuid sys-group-id
  sys-user-id vec-make vec-ref vec-set!)
(import coreutils/tar tar-field tar-fill! tar-reader tar-resolve!)
(import coreutils/text cu-fd-chunks cu-pad-right cu-run-part)

; the run ends: MSG said under the applet NAME's name, and the status 1
(def %rp-die
  (fn (_ name msg) (Err raise (lit rpm) (%str-concat (list name ": " msg)) ())))

(def %rp-why
  (fn (_ op name) (file-err-text (Err from-errno (Err errno-of -1) op name))))

; THUNK's status, or 1 where it ended the run, its message said
(def %rp-guarded
  (fn (_ thunk)
    (guard (e (if (pair? (filter (fn (_ l) (eq? (cu-err-label e) l))
                           (list (lit rpm) (lit gzip) (lit gzip-end) (lit cpio))))
                (do (file-write 2 (string-append (e msg) "\n")) 1)
                (error e)))
      (thunk))))

; --- the headers -----------------------------------------------------------------

; N bytes of RD as a string, or the run ends as xread ends it
(def %rp-read
  (fn (_ name rd n)
    (let ((s (str-make-raw (if (> n 0) n 1))))
      (if (< (tar-fill! rd s 0 n) n) (%rp-die name "short read") s))))

; the byte at I of S, 0 to 255
(def %rp-b (fn (_ s i) (bit-and (char->integer (byte-at s i)) 255)))

; the 4 bytes at I of S, as ntohl reads them into an int: the first byte's top
; bit is the sign, so no number past 2^31 is ever made
(def %rp-be32
  (fn (_ s i)
    (let ((a (%rp-b s i)))
      (+ (* (if (>= a 128) (- a 256) a) 16777216)
         (+ (* (%rp-b s (+ i 1)) 65536) (+ (* (%rp-b s (+ i 2)) 256) (%rp-b s (+ i 3))))))))

(def %rp-be16 (fn (_ s i) (+ (* (%rp-b s i) 256) (%rp-b s (+ i 1)))))

(def %rp-magic?
  (fn (_ h)
    (if (= (%rp-b h 0) 142)
      (if (= (%rp-b h 1) 173) (if (= (%rp-b h 2) 232) (= (%rp-b h 3) 1) #f) #f)
      #f)))

; An entry, in a vector: its tag, type, where its data is in the file and its
; count.  A store, (AT SIZE . BYTES): where it starts in the file, how many
; bytes it has and what they are.  The package, in a vector: its entries, how
; many, and the two stores.
(def %rp-tag (fn (_ e) (vec-ref e 0)))
(def %rp-type (fn (_ e) (vec-ref e 1)))
(def %rp-at (fn (_ e) (vec-ref e 2)))
(def %rp-count (fn (_ e) (vec-ref e 3)))

; RD's two headers, read as rpm_gettags reads them; FILE is the name its
; errors give
(def %rp-headers
  (fn (_ name file rd)
    (def entries (list ()))
    (def stores (list ()))
    (def pass
      (fn (self k pos)
        (if (= k 2) pos
          (let ((h (%rp-read name rd 16)))
            (do (unless (%rp-magic? h)
                  (%rp-die name (%str-concat (list "invalid RPM header magic in '" file "'"))))
                (let ((cnt (%rp-be32 h 8)) (size (%rp-be32 h 12)))
                  (let ((index (%rp-read name rd (* cnt 16)))
                        (store-at (+ pos (+ 16 (* cnt 16))))
                        (padded (if (= k 0) (* 8 (cu/ (+ size 7) 8)) size)))
                    (do (%rp-entries! entries index cnt store-at (if (= k 0) 743 0))
                        (let ((s (str-make-raw (if (> padded 0) padded 1))))
                          (let ((got (tar-fill! rd s 0 padded)))
                            (set-first! stores (pair (pair store-at (pair got s)) (first stores)))))
                        (self (+ k 1) (+ store-at padded))))))))))
    (do (pass 0 96)
        (let ((l (reverse (first entries))))
          (let ((v (vec-make (length l) ())))
            (do (%rp-fill! v l 0)
                (let ((p (vec-make 3 ())))
                  (do (vec-set! p 0 v) (vec-set! p 1 (length l)) (vec-set! p 2 (first stores))
                      p))))))))

; the CNT entries of INDEX onto the cell ENTRIES, newest first, their data at
; STORE-AT and their tags less LESS
(def %rp-entries!
  (fn (_ entries index cnt store-at less)
    (def go
      (fn (self i)
        (if (< i cnt)
          (let ((e (vec-make 4 ())) (b (* i 16)))
            (do (vec-set! e 0 (- (%rp-be32 index b) less))
                (vec-set! e 1 (%rp-be32 index (+ b 4)))
                (vec-set! e 2 (+ store-at (%rp-be32 index (+ b 8))))
                (vec-set! e 3 (%rp-be32 index (+ b 12)))
                (set-first! entries (pair e (first entries)))
                (self (+ i 1))))
          ())))
    (go 0)))

(def %rp-fill!
  (fn (self v l i) (if (null? l) v (do (vec-set! v i (first l)) (self v (rest l) (+ i 1))))))

; the entry for TAG, found as musl's bsearch finds it, or nil
(def %rp-find
  (fn (_ pkg tag)
    (def v (vec-ref pkg 0))
    (def go
      (fn (self base nel)
        (if (<= nel 0) ()
          (let ((try (+ base (cu/ nel 2))))
            (let ((d (- tag (%rp-tag (vec-ref v try)))))
              (match
                ((< d 0) (self base (cu/ nel 2)))
                ((> d 0) (self (+ try 1) (- nel (+ (cu/ nel 2) 1))))
                (#t (vec-ref v try))))))))
    (go 0 (vec-ref pkg 1))))

; (STORE . I): the store holding the file's byte AT, and where in it; nil
; where none does
(def %rp-where
  (fn (_ pkg at)
    (def go
      (fn (self l)
        (let ((s (if (null? l) () (first l))))
          (match
            ((null? l) ())
            ((if (>= at (first s)) (< at (+ (first s) (first (rest s)))) #f)
              (pair s (- at (first s))))
            (#t (self (rest l)))))))
    (go (vec-ref pkg 2))))

(def %rp-bytes (fn (_ store) (rest (rest store))))

; the string at I of STORE, to its NUL or the store's end: read byte by byte,
; as a substring of the store stops at its first NUL
(def %rp-cstr
  (fn (_ store i) (tar-field (%rp-bytes store) i (- (first (rest store)) i))))

; rpm_getstr: the INDEXth string of TAG, or nil
(def %rp-str
  (fn (_ pkg tag index)
    (let ((e (%rp-find pkg tag)))
      (if (if (null? e) #t (>= index (%rp-count e))) ()
        (if (pair? (filter (fn (_ k) (= k (%rp-type e))) (list 6 9 8)))
          (let ((w (%rp-where pkg (%rp-at e))))
            (if (null? w) ()
              (let ((s (first w)))
                (def walk
                  (fn (self i k)
                    (if (= k 0) (%rp-cstr s i)
                      (self (+ i (+ (byte-len (%rp-cstr s i)) 1)) (- k 1)))))
                (walk (rest w) index))))
          ())))))

; rpm_getint: the INDEXth number of TAG, or -1
(def %rp-int
  (fn (_ pkg tag index)
    (let ((e (%rp-find pkg tag)))
      (if (if (null? e) #t (>= index (%rp-count e))) -1
        (let ((w (%rp-where pkg (%rp-at e))) (type (%rp-type e)))
          (match
            ((null? w) -1)
            ((= type 4) (%rp-be32 (%rp-bytes (first w)) (+ (rest w) (* index 4))))
            ((= type 3) (%rp-be16 (%rp-bytes (first w)) (+ (rest w) (* index 2))))
            ((= type 2)
              (let ((b (%rp-b (%rp-bytes (first w)) (+ (rest w) index)))) (if (>= b 128) (- b 256) b)))
            (#t -1)))))))

(def %rp-count-of
  (fn (_ pkg tag) (let ((e (%rp-find pkg tag))) (if (null? e) 0 (%rp-count e)))))

; printf's %s of a string that may be nil
(def %rp-s (fn (_ s) (if (null? s) "(null)" s)))

; --- the package's source -----------------------------------------------------------

; FILE's reader, or standard input's past the lead where FILE is nil, as
; rpm_gettags opens it: (FD . READER)
(def %rp-open
  (fn (_ name file)
    (tar-resolve!)
    (if (null? file)
      (if (< (file-seek 0 96) 0)
        (%rp-die name (string-append "lseek(96, 1): " (%rp-why (lit lseek) "-")))
        (pair 0 (tar-reader (cu-fd-chunks 0 "-"))))
      (let ((fd (file-open-or-err file-open-read file)))
        (if (Err err? fd)
          (%rp-die name (%str-concat (list "can't open '" file "': " (file-err-text fd))))
          (do (file-seek fd 96) (pair fd (tar-reader (cu-fd-chunks fd file)))))))))

; what RD has not handed out yet, as a piece source
(def %rp-rest
  (fn (_ rd)
    (def p (vec-ref rd 1))
    (def at (if (null? (vec-ref rd 2)) 0 (vec-ref rd 2)))
    (def held (list (if (null? p) #f (< at (rest p)))))
    (fn (_ . how)
      (if (pair? how) ((vec-ref rd 0) (first how))
        (if (first held)
          (do (set-first! held #f) (cu-run-part p at (rest p)))
          ((vec-ref rd 0)))))))

; --- rpm2cpio ------------------------------------------------------------------------

(def %TAG-NAME 1000)
(def %TAG-VERSION 1001)
(def %TAG-RELEASE 1002)
(def %TAG-SUMMARY 1004)
(def %TAG-DESCRIPTION 1005)
(def %TAG-BUILDTIME 1006)
(def %TAG-BUILDHOST 1007)
(def %TAG-SIZE 1009)
(def %TAG-VENDOR 1011)
(def %TAG-LICENSE 1014)
(def %TAG-GROUP 1016)
(def %TAG-URL 1020)
(def %TAG-FILEFLAGS 1037)
(def %TAG-FILEUSERNAME 1039)
(def %TAG-FILEGROUPNAME 1040)
(def %TAG-SOURCERPM 1044)
(def %TAG-PREFIXS 1098)
(def %TAG-DIRINDEXES 1116)
(def %TAG-BASENAMES 1117)
(def %TAG-DIRNAMES 1118)
(def %TAG-PAYLOADCOMPRESSOR 1125)

(def %RPMFILE-CONFIG 1)
(def %RPMFILE-DOC 2)

; rpm2cpio_main: ARGV's first word is the package, standard input without
; one; no option is read
(def %rp2-run
  (fn (_ argv)
    (def file (if (pair? argv) (first argv) ()))
    (def o (%rp-open "rpm2cpio" file))
    (def rd (rest o))
    (def pkg (%rp-headers "rpm2cpio" (if (null? file) "standard output" file) rd))
    (def c (%rp-str pkg %TAG-PAYLOADCOMPRESSOR 0))
    (gz-unpack-to "rpm2cpio" (%rp-rest rd) 1
      (if (if (null? c) #f (string=? c "lzma")) (lit lzma) ()))))

(def cu-rpm2cpio
  (fn (_ argv stdin-thunk) (%rp-guarded (fn (_) (%rp2-run argv)))))

; --- rpm -----------------------------------------------------------------------------

; what the options ask, as rpm_main's getopt loop sets its bits: (lit usage),
; or (FUNC . OPERANDS).  The words are read in order, up to the first that is
; not an option, as musl's getopt reads them; a letter rpm does not take is
; refused before the applet runs, by the declared row.
(def %rp-func
  (fn (_ argv)
    (def letters
      (fn (self w i func)
        (if (>= i (byte-len w)) func
          (let ((c (byte-at w i)))
            (match
              ((= c 105) (self w (+ i 1) (if (= func 0) 2 (bit-or func 4))))      ; i
              ((= c 113) (if (= func 0) (self w (+ i 1) 1) (lit usage)))          ; q
              ((= c 112) (self w (+ i 1) (bit-or func 8)))                        ; p
              ((= c 108) (self w (+ i 1) (bit-or func 16)))                       ; l
              ((= c 100) (self w (+ i 1) (bit-or func 48)))                       ; d
              ((= c 99) (self w (+ i 1) (bit-or func 80)))                        ; c
              (#t (lit usage)))))))
    (def words
      (fn (self l func)
        (match
          ((null? l) (pair func ()))
          ((string=? (first l) "--") (pair func (rest l)))
          ((if (> (byte-len (first l)) 1) (= (byte-at (first l) 0) 45) #f)
            (let ((f (letters (first l) 1 func)))
              (if (eq? f (lit usage)) f (self (rest l) f))))
          (#t (pair func l)))))
    (words argv 0)))

; the info -qpi prints, in rpm_main's order
(def %rp-info
  (fn (_ pkg)
    (def line (fn (_ k v) (file-write 1 (%str-concat (list (cu-pad-right k 12) ": " v "\n")))))
    (def opt (fn (_ k v) (if (null? v) () (line k v))))
    (def src (%rp-str pkg %TAG-SOURCERPM 0))
    (def built (%rp-int pkg %TAG-BUILDTIME 0))
    (def prefix (%rp-str pkg %TAG-PREFIXS 0))
    (do (line "Name" (%rp-s (%rp-str pkg %TAG-NAME 0)))
        (line "Version" (%rp-s (%rp-str pkg %TAG-VERSION 0)))
        (line "Release" (%rp-s (%rp-str pkg %TAG-RELEASE 0)))
        (line "Group" (%rp-s (%rp-str pkg %TAG-GROUP 0)))
        (line "Size" (cu-int->str (%rp-int pkg %TAG-SIZE 0)))
        (line "License" (%rp-s (%rp-str pkg %TAG-LICENSE 0)))
        (line "Source RPM" (if (null? src) "(none)" src))
        (line "Build Date" (cu-date-fmt "%a %d %b %Y %T %Z" (cu-date-split built #f) built))
        (line "Build Host" (%rp-s (%rp-str pkg %TAG-BUILDHOST 0)))
        (line "Relocations" (if (null? prefix) "(not relocatable)" prefix))
        (opt "Vendor" (%rp-str pkg %TAG-VENDOR 0))
        (opt "URL" (%rp-str pkg %TAG-URL 0))
        (line "Summary" (%rp-s (%rp-str pkg %TAG-SUMMARY 0)))
        (file-write 1 (%str-concat (list "Description :\n" (%rp-s (%rp-str pkg %TAG-DESCRIPTION 0)) "\n"))))))

; the files -qpl lists, those -qpd or -qpc chooses by their flags
(def %rp-list
  (fn (_ pkg func)
    (def want (bit-and func 96))
    (def go
      (fn (self it n)
        (if (< it n)
          (let ((flags (%rp-int pkg %TAG-FILEFLAGS it)))
            (do (if (match
                      ((= want 32) (not (= (bit-and flags %RPMFILE-DOC) 0)))
                      ((= want 64) (not (= (bit-and flags %RPMFILE-CONFIG) 0)))
                      ((= want 96) (not (= (bit-and flags 3) 0)))
                      (#t #t))
                  (file-write 1 (%str-concat
                                  (list (%rp-s (%rp-str pkg %TAG-DIRNAMES (%rp-int pkg %TAG-DIRINDEXES it)))
                                        (%rp-s (%rp-str pkg %TAG-BASENAMES it)) "\n")))
                  ())
                (self (+ it 1) n)))
          ())))
    (go 0 (%rp-count-of pkg %TAG-BASENAMES))))

; each package FILES names, queried as FUNC asks
; -qp of PKG, as FUNC's bits ask
(def %rp-query
  (fn (_ pkg func)
    (do (if (= (bit-and func 20) 0)
          (file-write 1 (%str-concat
                          (list (%rp-s (%rp-str pkg %TAG-NAME 0)) "-"
                                (%rp-s (%rp-str pkg %TAG-VERSION 0)) "-"
                                (%rp-s (%rp-str pkg %TAG-RELEASE 0)) "\n")))
          ())
        (if (= (bit-and func 4) 0) () (%rp-info pkg))
        (if (= (bit-and func 16) 0) () (%rp-list pkg func)))))

; --- -i --------------------------------------------------------------------------

; loop_through_files: (NAME . INDEX) for each of PKG's files, its directory's
; name and its own joined, up to the first index with no name
(def %rp-files
  (fn (_ pkg)
    (def go
      (fn (self i acc)
        (let ((b (%rp-str pkg %TAG-BASENAMES i)))
          (if (null? b) (reverse acc)
            (self (+ i 1)
              (pair (pair (string-append (%rp-s (%rp-str pkg %TAG-DIRNAMES (%rp-int pkg %TAG-DIRINDEXES i))) b) i)
                    acc))))))
    (go 0 ())))

; fileaction_dobackup: a configuration file that is there, a regular file,
; copied to NAME.rpmorig, its owner, mode and times kept, and removed -- one
; there before is replaced, as copy_file replaces it
(def %rp-backup!
  (fn (_ pkg f)
    (def name (first f))
    (def st (if (= (bit-and (%rp-int pkg %TAG-FILEFLAGS (rest f)) %RPMFILE-CONFIG) 0) ()
              (file-lstat-full name)))
    (if (if (null? st) #t (not (= (bit-and (cu-stat-get st (lit mode)) 61440) 32768))) ()
      (let ((to (string-append name ".rpmorig")))
        (do (guard (e ()) (file-unlink to))
            (file-copy name to)
            (guard (e ()) (file-chown to (cu-stat-get st (lit uid)) (cu-stat-get st (lit gid))))
            (guard (e ()) (file-chmod to (bit-and (cu-stat-get st (lit mode)) 4095)))
            (guard (e ()) (file-set-times to (cu-stat-get st (lit atime)) (cu-stat-get st (lit mtime))))
            (guard (e ()) (file-unlink name)))))))

; fileaction_setowngrp: the file given to its user and group by their names,
; or to the run's own ids where the system knows no such name
(def %rp-own!
  (fn (_ pkg f)
    (def id
      (fn (_ tag look own)
        (let ((n (%rp-str pkg tag (rest f))))
          (let ((v (if (null? n) () (look n)))) (if (null? v) (own) v)))))
    (guard (e ())
      (file-chown (first f) (id %TAG-FILEUSERNAME sys-user-id sys-getuid)
                  (id %TAG-FILEGROUPNAME sys-group-id sys-getgid)))))

; -i of PKG, its payload read from RD: the configuration files backed up, the
; payload extracted -- a binary package's at /, a source package's here, the
; run left where it is for the packages after -- and each file's owner set
(def %rp-install
  (fn (_ pkg rd)
    (def files (%rp-files pkg))
    (do (map (fn (_ f) (%rp-backup! pkg f)) files)
        (if (null? (%rp-str pkg %TAG-SOURCERPM 0)) () (Sys chdir "/"))
        (let ((src (gz-unpacked-pieces "rpm" (%rp-rest rd))))
          (guard (e (do (src (lit close)) (error e)))
            (do (cp-rpm-extract "rpm" src) (src (lit close)))))
        (map (fn (_ f) (%rp-own! pkg f)) files))))

; each of FILES read, then installed or queried as FUNC asks, as rpm_main's
; loop takes them: a package that asks neither is the usage
(def %rp-run
  (fn (_ func files)
    (def go
      (fn (self l)
        (if (null? l) 0
          (let ((o (%rp-open "rpm" (first l))))
            (let ((pkg (%rp-headers "rpm" (first l) (rest o))))
              (match
                ((not (= (bit-and func 2) 0))
                  (do (%rp-install pkg (rest o)) (file-close (first o)) (self (rest l))))
                ((= (bit-and func 9) 9)
                  (do (%rp-query pkg func) (file-close (first o)) (self (rest l))))
                (#t (do (file-close (first o)) (cu-usage "rpm")))))))))
    (go files)))

(def cu-rpm
  (fn (_ argv stdin-thunk)
    (%rp-guarded
      (fn (_)
        (let ((f (%rp-func argv)))
          (match
            ((eq? f (lit usage)) (cu-usage "rpm"))
            ((null? (rest f)) (cu-usage "rpm"))
            (#t (%rp-run (first f) (rest f)))))))))

(provide coreutils/rpm cu-rpm cu-rpm2cpio)
