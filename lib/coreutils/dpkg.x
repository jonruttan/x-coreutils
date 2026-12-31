; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/dpkg.x -- dpkg
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; busybox's dpkg (archival/dpkg.c).  -l lists the packages of
; /var/lib/dpkg/status, those whose names PATTERN matches where one is given.
; -i puts each .deb named in: its control files to /var/lib/dpkg/info, its
; preinst run, its data unpacked over / and listed, then, once all are
; unpacked, each one's postinst run.  -u stops before the postinst;
; --configure runs it for packages already unpacked.  -r runs a package's
; prerm and removes its files but its configuration files and postrm; -P
; removes those too, and runs the postrm.  The dependencies are
; checked first, unless -F depends or --force-depends; a package installed
; is removed before the new one is unpacked.  The status file is written
; again at the end, the old one kept as status.udeb.bak.
;
; The data is made as dpkg's sub-archive makes it: each name's leading /, ./
; and ../ taken off and / put before it, the old file removed, no leading
; directory made, the owners and permissions given.  A hard link, or a
; symbolic one that is absolute or passes through .., is made once the
; archive's members are, to its target as the archive names it.  A
; configuration file already there whose MD5 line the old package's
; md5sums do not hold is made as NAME.dpkg-new and listed as NAME.  A
; script is run through /bin/sh as system(3) runs it, and a failure is
; said with system's status.
;
; Where busybox reads memory it does not hold, this does not follow it: a
; conflict naming a package with no status is no conflict here, and a
; stanza of the status file with no Package is passed over, and left out
; when the file is written again.
;
; The status file is read as busybox reads it: stanzas ended by a blank
; line, each field a name, a colon and a value that may run on over lines
; that start with a space.  A stanza with no Version is passed over.  Every
; name, version and status is kept in a table of strings, the packages in a
; second and their statuses in a third, each hashed by busybox's make_hash
; and probed down by its second hash, with the same primes, so the tables
; hold each one in the slot busybox's do.  -l walks the status table in slot
; order, which is the order busybox lists them in.
;
; make_hash's sum is taken as a 64-bit unsigned long takes it, and a byte as
; unsigned, as on the aarch64 and x86_64 builds for ASCII names; the start
; slot is taken of the sum cut to 32 bits, as its cast to unsigned cuts it,
; and the step of the whole sum.  A field whose value is empty at the very
; end of a stanza, which busybox reads past the end of its buffer, ends the
; stanza here.

(module coreutils/dpkg)

(import coreutils/cli cu-opts cu-usage)
(import coreutils/dpkgdeb deb-members)
(import coreutils/find cu-glob?)
(import coreutils/hash cu-md5)
(import coreutils/prims append bit-and bit-or byte-at byte-len cu-err-label cu-int->str
  cu-stdin-to-command! file-close file-err-text file-exists? file-lstat-file-type file-open-or-err
  file-open-read file-open-write file-read-all file-rename file-rmdir file-unlink file-write
  filter length map reverse set-first! str-make-raw string-append string=? substring
  sys-exec-or-err sys-exit sys-fork sys-signal sys-wait-status vec-build vec-make vec-ref
  vec-set!)
(import coreutils/tar tar-field tar-fill! tar-resolve! tar-skip! tar-sub-each tar-sub-make! tm-name tm-size)
(import coreutils/text cu-fd-chunks cu-pad-right cu-run-text)

; the run ends: MSG said under dpkg's name, and the status 1
(def %dk-die (fn (_ msg) (Err raise (lit dpkg) (string-append "dpkg: " msg) ())))

; THUNK's status, or 1 where it ended the run, its message said; tar's, ar's
; and gzip's messages too, which carry dpkg's name
(def %dk-guarded
  (fn (_ thunk)
    (guard (e (if (pair? (filter (fn (_ l) (eq? (cu-err-label e) l))
                           (list (lit dpkg) (lit ar) (lit tar) (lit gzip) (lit gzip-end))))
                (do (file-write 2 (string-append (e msg) "\n")) 1)
                (error e)))
      (thunk))))

(def %dk-status-file "/var/lib/dpkg/status")

; --- the tables ---------------------------------------------------------------------

(def %DK-NAME-PRIME 16381)
(def %DK-PACKAGE-PRIME 10007)
(def %DK-STATUS-PRIME 8191)

; The run's tables, in a vector: the strings, the packages and the statuses.
; A package is a vector of NAME VERSION EDGES, each a slot of the strings and
; EDGES a list of edges, oldest first; an edge a vector of OPERATOR TYPE NAME
; VERSION.  A status is (PACKAGE . STATUS), the slot of each.
(def %dk-tables
  (fn (_)
    (vec-build 3
      (fn (_ i)
        (match ((= i 0) (vec-make (+ %DK-NAME-PRIME 1) ()))
               ((= i 1) (vec-make (+ %DK-PACKAGE-PRIME 1) ()))
               (#t (vec-make (+ %DK-STATUS-PRIME 1) ())))))))

(def %dk-names (fn (_ db) (vec-ref db 0)))
(def %dk-packages (fn (_ db) (vec-ref db 1)))
(def %dk-statuses (fn (_ db) (vec-ref db 2)))

; the string in slot N, or "" where there is none
(def %dk-str
  (fn (_ db n) (let ((s (vec-ref (%dk-names db) n))) (if (null? s) "" s))))

(def %dk-b (fn (_ s i) (bit-and (byte-at s i) 255)))

; make_hash: KEY's (START . DECREMENT) in a table of PRIME slots
(def %dk-hash
  (fn (_ key prime)
    (def n (byte-len key))
    (def go
      (fn (self i h)
        (if (>= i n) h
          (let ((c (%dk-b key i)))
            (self (+ i 1) (+ h (<< (+ c (%dk-b key (- i 1))) (% (* c i) 24))))))))
    (let ((h (if (= n 0) 0 (go 1 (%dk-b key 0)))))
      (pair (% (bit-and h 4294967295) prime) (+ 1 (% h (- prime 1)))))))

; the slot before AT, probing down by DEC, wrapping in PRIME
(def %dk-down
  (fn (_ at dec prime) (let ((a (- at dec))) (if (< a 0) (+ a prime) a))))

; search_name_hashtable: KEY's slot, the string added where it is not there
(def %dk-name
  (fn (_ db key)
    (def t (%dk-names db))
    (def h (%dk-hash key %DK-NAME-PRIME))
    (def go
      (fn (self at)
        (let ((s (vec-ref t at)))
          (match
            ((null? s) (do (vec-set! t at key) at))
            ((string=? s key) at)
            (#t (self (%dk-down at (rest h) %DK-NAME-PRIME)))))))
    (go (first h))))

; search_status_hashtable: the slot of the status of the package named KEY,
; or the empty slot where it would go
(def %dk-status-slot
  (fn (_ db key)
    (def t (%dk-statuses db))
    (def h (%dk-hash key %DK-STATUS-PRIME))
    (def go
      (fn (self at)
        (let ((s (vec-ref t at)))
          (match
            ((null? s) at)
            ((string=? key (%dk-str db (vec-ref (vec-ref (%dk-packages db) (first s)) 0))) at)
            (#t (self (%dk-down at (rest h) %DK-STATUS-PRIME)))))))
    (go (first h))))

; --- versions -------------------------------------------------------------------------

(def %dk-digit? (fn (_ c) (if (>= c 48) (<= c 57) #f)))
(def %dk-alpha? (fn (_ c) (let ((l (bit-or c 32))) (if (>= l 97) (<= l 122) #f))))

; S's byte at I, or 0 past its end
(def %dk-at (fn (_ s i) (if (< i (byte-len s)) (%dk-b s i) 0)))

; order: how a byte that is not a digit sorts
(def %dk-order
  (fn (_ c)
    (match ((= c 126) -1) ((= c 0) 0) ((%dk-digit? c) 0) ((%dk-alpha? c) c) (#t (+ c 256)))))

; version_compare_part: below 0, 0 or above, as VAL sorts against REF
(def %dk-compare-part
  (fn (_ val ref)
    (def at (fn (_ s i) (%dk-at s i)))
    (def go
      (fn (self v r)
        (if (if (= (at val v) 0) (= (at ref r) 0) #f) 0
          (let ((words
                  (fn (self v r)
                    (if (if (if (= (at val v) 0) #f (not (%dk-digit? (at val v)))) #t
                          (if (= (at ref r) 0) #f (not (%dk-digit? (at ref r)))))
                      (let ((vc (%dk-order (at val v))) (rc (%dk-order (at ref r))))
                        (if (= vc rc) (self (+ v 1) (+ r 1)) (list (- vc rc))))
                      (pair v r)))))
            (let ((w (words v r)))
              (if (null? (rest w)) (first w)
                (let ((zeros (fn (self s i) (if (= (at s i) 48) (self s (+ i 1)) i))))
                  (let ((v2 (zeros val (first w))) (r2 (zeros ref (rest w))))
                    (let ((digits
                            (fn (self v r diff)
                              (if (if (%dk-digit? (at val v)) (%dk-digit? (at ref r)) #f)
                                (self (+ v 1) (+ r 1) (if (= diff 0) (- (at val v) (at ref r)) diff))
                                (list v r diff)))))
                      (let ((d (digits v2 r2 0)))
                        (let ((v3 (first d)) (r3 (first (rest d))) (diff (first (rest (rest d)))))
                          (match
                            ((%dk-digit? (at val v3)) 1)
                            ((%dk-digit? (at ref r3)) -1)
                            ((not (= diff 0)) diff)
                            (#t (self v3 r3))))))))))))))
    (go 0 0)))

; atoi as an unsigned int takes it
(def %dk-atoi
  (fn (_ s)
    (def sp (fn (self i) (if (let ((c (%dk-at s i))) (if (= c 32) #t (if (>= c 9) (<= c 13) #f))) (self (+ i 1)) i)))
    (def i0 (sp 0))
    (def neg (= (%dk-at s i0) 45))
    (def i1 (if (if neg #t (= (%dk-at s i0) 43)) (+ i0 1) i0))
    (def go (fn (self i n) (if (%dk-digit? (%dk-at s i)) (self (+ i 1) (+ (* n 10) (- (%dk-at s i) 48))) n)))
    (let ((n (go i1 0))) (if (if neg (> n 0) #f) (- 4294967296 n) n))))

; the place of byte C in S, the last where LAST, or -1
(def %dk-find
  (fn (_ s c last)
    (def n (byte-len s))
    (def go
      (fn (self i found)
        (if (>= i n) found
          (if (= (%dk-b s i) c)
            (if last (self (+ i 1) i) i)
            (self (+ i 1) found)))))
    (go 0 -1)))

; version_compare: -1, 0 or 1, as the versions in slots A and B sort
(def %dk-version-compare
  (fn (_ db a b)
    (def split
      (fn (_ s)
        (let ((c (%dk-find s 58 #f)))
          (if (< c 0) (pair 0 s) (pair (%dk-atoi s) (substring s (+ c 1) (byte-len s)))))))
    (def x (split (%dk-str db a)))
    (def y (split (%dk-str db b)))
    (match
      ((< (first x) (first y)) -1)
      ((> (first x) (first y)) 1)
      (#t
        (let ((cut (fn (_ s) (let ((d (%dk-find s 45 #t)))
                               (if (< d 0) (pair s "") (pair (substring s 0 d) (substring s (+ d 1) (byte-len s))))))))
          (let ((u (cut (rest x))) (v (cut (rest y))))
            (let ((r (%dk-compare-part (first u) (first v))))
              (if (= r 0) (%dk-compare-part (rest u) (rest v)) r))))))))

(def %DK-VER-EQUAL 1)
(def %DK-VER-LESS 2)
(def %DK-VER-LESS-EQUAL 3)
(def %DK-VER-MORE 4)
(def %DK-VER-MORE-EQUAL 5)
(def %DK-VER-ANY 6)

; test_version: the versions in slots A and B stand as OP asks
(def %dk-test-version
  (fn (_ db a b op)
    (let ((r (%dk-version-compare db a b)))
      (match
        ((= op %DK-VER-ANY) #t)
        ((= op %DK-VER-EQUAL) (= r 0))
        ((= op %DK-VER-LESS) (< r 0))
        ((= op %DK-VER-LESS-EQUAL) (<= r 0))
        ((= op %DK-VER-MORE) (> r 0))
        ((= op %DK-VER-MORE-EQUAL) (>= r 0))
        (#t #f)))))

; search_package_hashtable: the slot of the package NAME whose version
; stands to VERSION as OP asks, or the empty slot where it would go
(def %dk-package-slot
  (fn (_ db name version op)
    (def t (%dk-packages db))
    (def h (%dk-hash (%dk-str db name) %DK-PACKAGE-PRIME))
    (def go
      (fn (self at)
        (let ((p (vec-ref t at)))
          (match
            ((null? p) at)
            ((if (= (vec-ref p 0) name)
               (if (= op %DK-VER-ANY) #t (%dk-test-version db (vec-ref p 1) version op))
               #f)
              at)
            (#t (self (%dk-down at (rest h) %DK-PACKAGE-PRIME)))))))
    (go (first h))))

; --- a stanza's fields ----------------------------------------------------------------

; read_package_field: the field of S at B, as (NAME VALUE . NEXT), NAME and
; VALUE nil where there is none and NEXT how far past B the next one starts
(def %dk-field
  (fn (_ s b)
    (def n (byte-len s))
    (def at (fn (_ i) (if (< (+ b i) n) (%dk-b s (+ b i)) 0)))
    (def go
      (fn (self off ns ne vs)
        (let ((next (+ off 1)) (c (at off)))
          (let ((blank (fn (_ ns vs)
                         (list (if (= ns off) (+ ns 1) ns) (if (= vs off) (+ vs 1) vs)))))
            (let ((st (match
                        ((= c 0) (list #t ns ne vs))
                        ((= c 58) (if (= ne 0) (list #f ns off next) (list #f ns ne vs)))
                        ((if (= c 10) (not (= (at next) 32)) #f) (list #t ns ne vs))
                        ((if (= c 10) #t (if (= c 9) #t (= c 32)))
                          (let ((r (blank ns vs))) (list #f (first r) ne (first (rest r)))))
                        (#t (list #f ns ne vs)))))
              (let ((ns (first (rest st))) (ne (first (rest (rest st)))) (vs (first (rest (rest (rest st))))))
                (if (not (first st)) (self next ns ne vs)
                  (let ((nl (- ne ns)) (vl (- off vs)))
                    (match
                      ((if (= nl 0) #t (if (> nl 0) (> vl 0) #f))
                        (pair (if (= nl 0) () (substring s (+ b ns) (+ b ne)))
                              (pair (if (> vl 0) (substring s (+ b vs) (+ b off)) ()) next)))
                      ; past the end of the stanza: busybox reads on beyond it
                      ((>= (+ b off) n) (pair () (pair () next)))
                      (#t (self (+ off 2) (+ off 1) 0 (+ off 1))))))))))))
    (go 0 0 0 0)))

; --- dependencies ---------------------------------------------------------------------

(def %DK-EDGE-PRE-DEPENDS 1)
(def %DK-EDGE-DEPENDS 3)
(def %DK-EDGE-REPLACES 5)
(def %DK-EDGE-PROVIDES 7)
(def %DK-EDGE-CONFLICTS 9)
(def %DK-EDGE-SUGGESTS 11)
(def %DK-EDGE-RECOMMENDS 13)
(def %DK-EDGE-ENHANCES 15)

; S's tokens between the bytes C, as strtok takes them: empty ones skipped
(def %dk-tokens
  (fn (_ s c)
    (def n (byte-len s))
    (def go
      (fn (self i start acc)
        (match
          ((>= i n) (reverse (if (> i start) (pair (substring s start i) acc) acc)))
          ((= (%dk-b s i) c) (self (+ i 1) (+ i 1) (if (> i start) (pair (substring s start i) acc) acc)))
          (#t (self (+ i 1) start acc)))))
    (go 0 0 ())))

; how many of S's bytes from I are among CS: strspn
(def %dk-span
  (fn (_ s i cs)
    (if (if (< i (byte-len s)) (>= (%dk-find cs (%dk-b s i) #f) 0) #f) (+ 1 (%dk-span s (+ i 1) cs)) 0)))

; how many of S's bytes from I are not among CS: strcspn
(def %dk-cspan
  (fn (_ s i cs)
    (if (if (< i (byte-len s)) (< (%dk-find cs (%dk-b s i) #f) 0) #f) (+ 1 (%dk-cspan s (+ i 1) cs)) 0)))

; strncmp of A and B over N bytes is 0
(def %dk-same-n?
  (fn (_ a b n)
    (def go (fn (self i) (if (>= i n) #t (if (= (%dk-at a i) (%dk-at b i)) (if (= (%dk-at a i) 0) #t (self (+ i 1))) #f))))
    (go 0)))

; the operator of OP, N bytes of < = and >, as busybox's strncmp chain picks it
(def %dk-operator
  (fn (_ op n)
    (match
      ((%dk-same-n? op "=" n) %DK-VER-EQUAL)
      ((%dk-same-n? op "<<" n) %DK-VER-LESS)
      ((%dk-same-n? op "<=" n) %DK-VER-LESS-EQUAL)
      ((%dk-same-n? op ">>" n) %DK-VER-MORE)
      ((%dk-same-n? op ">=" n) %DK-VER-MORE-EQUAL)
      (#t (%dk-die "illegal operator")))))

; an edge of TYPE for one alternative, ALT, its strings added: the version
; first, then the name, as add_split_dependencies adds them
(def %dk-edge
  (fn (_ db alt type)
    (def a (substring alt (%dk-span alt 0 " ") (byte-len alt)))
    (def paren (%dk-find a 40 #f))
    (def vo
      (if (< paren 0) (pair %DK-VER-ANY (%dk-name db "ANY"))
        (let ((v (+ paren (%dk-span a paren " ("))))
          (let ((k (%dk-span a v "<=>")))
            (let ((op (if (> k 0) (%dk-operator (substring a v (+ v k)) k) 0)))
              (let ((w (+ (+ v k) (%dk-span a (+ v k) " "))))
                (pair op (%dk-name db (substring a w (+ w (%dk-cspan a w " )")))))))))))
    (def name (%dk-name db (substring a 0 (%dk-cspan a 0 " ("))))
    (vec-build 4 (fn (_ i) (match ((= i 0) (first vo)) ((= i 1) type) ((= i 2) name) (#t (rest vo)))))))

; add_split_dependencies: the edges LINE gives a field of TYPE, in order --
; an OR edge first where a dependency has alternatives, naming the whole of
; it and counting them
(def %dk-split
  (fn (_ db line type)
    (def one
      (fn (_ field0)
        (let ((field (substring field0 (%dk-span field0 0 " ") (byte-len field0))))
          (let ((alts (%dk-tokens field 124)))
            (if (null? alts) ()
              (let ((or-name (if (if (if (= type %DK-EDGE-DEPENDS) #t (= type %DK-EDGE-PRE-DEPENDS))
                                   (not (string=? field (first alts))) #f)
                               (%dk-name db field) ())))
                (let ((edges (map (fn (_ alt) (%dk-edge db alt type)) alts)))
                  (if (null? or-name) edges
                    (pair (vec-build 4 (fn (_ i) (match ((= i 0) 0) ((= i 1) (+ type 1)) ((= i 2) or-name)
                                                         (#t (length alts)))))
                          edges)))))))))
    (def go (fn (self fs) (if (null? fs) () (append (one (first fs)) (self (rest fs))))))
    (go (%dk-tokens line 44))))

; --- a stanza -------------------------------------------------------------------------

(def %dk-field-types
  (list (pair "Pre-Depends" %DK-EDGE-PRE-DEPENDS) (pair "Depends" %DK-EDGE-DEPENDS)
        (pair "Replaces" %DK-EDGE-REPLACES) (pair "Provides" %DK-EDGE-PROVIDES)
        (pair "Conflicts" %DK-EDGE-CONFLICTS) (pair "Suggests" %DK-EDGE-SUGGESTS)
        (pair "Recommends" %DK-EDGE-RECOMMENDS) (pair "Enhances" %DK-EDGE-ENHANCES)))

; fill_package_struct: the package stanza S names put in its slot, which is
; answered, or -1 where it names no version
(def %dk-fill
  (fn (_ db s)
    (def node (vec-build 3 (fn (_ i) (match ((= i 0) 0) ((= i 1) (%dk-name db "unknown")) (#t ())))))
    (def n (byte-len s))
    (def go
      (fn (self at)
        (if (>= at n) ()
          (let ((f (%dk-field s at)))
            (let ((name (first f)) (value (first (rest f))))
              (do (if (null? name) ()
                    (match
                      ((string=? name "Package") (vec-set! node 0 (%dk-name db value)))
                      ((string=? name "Version") (vec-set! node 1 (%dk-name db value)))
                      (#t (let ((t (filter (fn (_ p) (string=? (first p) name)) %dk-field-types)))
                            (if (null? t) ()
                              (vec-set! node 2 (append (vec-ref node 2) (%dk-split db value (rest (first t))))))))))
                  (self (+ at (rest (rest f))))))))))
    (do (go 0)
        (if (= (vec-ref node 1) (%dk-name db "unknown")) -1
          (let ((slot (%dk-package-slot db (vec-ref node 0) (vec-ref node 1) %DK-VER-EQUAL)))
            (do (vec-set! (%dk-packages db) slot node) slot))))))

; S's KEY field as busybox's strstr finds it: from past the first KEY, its
; blanks skipped, to the line's end; nil where there is none
(def %dk-after
  (fn (_ s key)
    (def n (byte-len s))
    (def k (byte-len key))
    (def find
      (fn (self i)
        (match
          ((> (+ i k) n) -1)
          ((string=? (substring s i (+ i k)) key) i)
          (#t (self (+ i 1))))))
    (let ((i (find 0)))
      (if (< i 0) ()
        (let ((v (+ (+ i k) (%dk-span s (+ i k) " \n\t"))))
          (substring s v (+ v (%dk-cspan s v "\n"))))))))

(def %dk-status-of (fn (_ s) (%dk-after s "Status:")))

; --- the status file ------------------------------------------------------------------

; the place of the first blank line's two newlines in S from I, or -1
(def %dk-blank-line
  (fn (_ s i)
    (def n (byte-len s))
    (def go (fn (self k) (if (>= (+ k 1) n) -1 (if (if (= (%dk-b s k) 10) (= (%dk-b s (+ k 1)) 10) #f) k (self (+ k 1))))))
    (go i)))

; each stanza of the status file handed to ONE as xmalloc_fgetline_str reads
; it: up to a blank line, that line's newlines left off, the last one
; whatever is left
(def %dk-stanzas
  (fn (_ one)
    (def fd (file-open-or-err file-open-read %dk-status-file))
    (def go
      (fn (self src pending)
        (let ((k (%dk-blank-line pending 0)))
          (if (>= k 0)
            (do (one (substring pending 0 k)) (self src (substring pending (+ k 2) (byte-len pending))))
            (let ((p (src)))
              (if (if (Err err? p) #t (= (rest p) 0))
                (if (= (byte-len pending) 0) () (one pending))
                (self src (string-append pending (cu-run-text p)))))))))
    (if (Err err? fd)
      (%dk-die (%str-concat (list "can't open '" %dk-status-file "': " (file-err-text fd))))
      (do (go (cu-fd-chunks fd %dk-status-file) "") (file-close fd)))))

; index_status_file: each stanza of the status file put in the tables with
; its status
(def %dk-index
  (fn (_ db)
    (%dk-stanzas
      (fn (_ s)
        (let ((p (%dk-fill db s)))
          (if (= p -1) ()
            (let ((status (let ((v (%dk-status-of s))) (if (null? v) 0 (%dk-name db v)))))
              (vec-set! (%dk-statuses db)
                        (%dk-status-slot db (%dk-str db (vec-ref (vec-ref (%dk-packages db) p) 0)))
                        (pair p status)))))))))

; --- -l ---------------------------------------------------------------------------------

; list_packages: each status in slot order, those PATTERN matches where it
; is not nil, as two letters, the name and the version
(def %dk-list
  (fn (_ db pattern)
    (def t (%dk-statuses db))
    (def line
      (fn (_ st)
        (let ((s (%dk-str db (rest st))) (p (vec-ref (%dk-packages db) (first st))))
          (let ((name (%dk-str db (vec-ref p 0))))
            (if (if (null? pattern) #f (not (cu-glob? pattern name))) ()
              (let ((two (fn (self j spaces)
                           (if (if (< j (byte-len s)) (< spaces 2) #f)
                             (self (+ j 1) (if (= (%dk-b s j) 32) (+ spaces 1) spaces))
                             j))))
                (let ((j (two 0 0)))
                  (file-write 1
                    (%str-concat
                      (list (if (if (> (byte-len s) 0) (= (%dk-b s 0) 105) #f) "i" "r")
                            (if (< j (byte-len s)) (substring s j (+ j 1)) "\0")
                            "  " (cu-pad-right name 14) " " (%dk-str db (vec-ref p 1)) "\n"))))))))))
    (def go
      (fn (self i)
        (if (> i %DK-STATUS-PRIME) ()
          (do (let ((st (vec-ref t i))) (if (null? st) () (line st)))
              (self (+ i 1))))))
    (do (file-write 1 "    Name           Version\n+++-==============-==============\n")
        (go 0))))

; --- statuses ---------------------------------------------------------------------------

(def %dk-status (fn (_ db s) (vec-ref (%dk-statuses db) s)))

; get_status: the string slot of word K -- 1 the want, 2 the flag, 3 the
; state -- of the status in status slot S
(def %dk-get-status
  (fn (_ db s k)
    (def str (%dk-str db (rest (%dk-status db s))))
    (def skip
      (fn (self i k)
        (if (<= k 1) i
          (let ((j (+ i (%dk-cspan str i " ")))) (self (+ j (%dk-span str j " ")) (- k 1))))))
    (def i (skip 0 k))
    (%dk-name db (substring str i (+ i (%dk-cspan str i " \n"))))))

(def %dk-word (fn (_ db s k) (%dk-str db (%dk-get-status db s k))))

; set_status: word K of the status in slot S made WORD
(def %dk-set-status!
  (fn (_ db s word k)
    (def v (%dk-name db word))
    (def want (%dk-get-status db s 1))
    (def flag (%dk-get-status db s 2))
    (def state (%dk-get-status db s 3))
    (def ws (match ((= k 1) (list v flag state)) ((= k 2) (list want v state)) (#t (list want flag v))))
    (vec-set! (%dk-statuses db) s
              (pair (first (%dk-status db s))
                    (%dk-name db (Str8 join " " (map (fn (_ w) (%dk-str db w)) ws)))))))

; describe_status: what the status in slot S says of its package
(def %dk-describe
  (fn (_ db s)
    (def st (%dk-status db s))
    (if (if (null? st) #t (= (rest st) 0)) "is not installed or flagged to be installed"
      (let ((want (%dk-word db s 1)) (state (%dk-word db s 3)))
        (match
          ((if (string=? state "installed") (string=? want "install") #f) "is installed")
          ((if (string=? state "installed") (string=? want "deinstall") #f) "is marked to be removed")
          ((if (string=? state "installed") (string=? want "purge") #f) "is marked to be purged")
          ((string=? want "unknown") "is in an indeterminate state")
          ((string=? want "install") "is marked to be installed")
          (#t "is not installed or flagged to be installed"))))))

(def %dk-package (fn (_ db p) (vec-ref (%dk-packages db) p)))
(def %dk-package-name (fn (_ db p) (%dk-str db (vec-ref (%dk-package db p) 0))))
(def %dk-package-version (fn (_ db p) (%dk-str db (vec-ref (%dk-package db p) 1))))

; the status slot of the package in package slot P
(def %dk-status-of-package (fn (_ db p) (%dk-status-slot db (%dk-package-name db p))))

; --- dependencies -------------------------------------------------------------------------

; package_satisfies_dependency: the package in slot P is installed, for a
; pre-dependency, or wanted installed, for a dependency
(def %dk-satisfies?
  (fn (_ db p type)
    (def s (%dk-status-of-package db p))
    (match
      ((null? (%dk-status db s)) #f)
      ((= type %DK-EDGE-PRE-DEPENDS) (string=? (%dk-word db s 3) "installed"))
      ((= type %DK-EDGE-DEPENDS) (string=? (%dk-word db s 1) "install"))
      (#t #f))))

; search_for_provides: the first package slot after START whose package
; provides the name in string slot NEEDLE, or -1
(def %dk-provider
  (fn (_ db needle start)
    (def t (%dk-packages db))
    (def go
      (fn (self i)
        (if (>= i %DK-PACKAGE-PRIME) -1
          (let ((p (vec-ref t i)))
            (if (if (null? p) #f
                  (pair? (filter (fn (_ e) (if (= (vec-ref e 1) %DK-EDGE-PROVIDES) (= (vec-ref e 2) needle) #f))
                                 (vec-ref p 2))))
              i (self (+ i 1)))))))
    (go (+ start 1))))

; EDGE's package slot: the package it names standing to its version as its
; operator asks
(def %dk-edge-slot
  (fn (_ db e) (%dk-package-slot db (vec-ref e 2) (vec-ref e 3) (vec-ref e 0))))

; check_deps's first pass: each name a package to be put in provides made a
; package of where there is none
(def %dk-provides!
  (fn (_ db debs)
    (map (fn (_ d)
           (map (fn (_ e)
                  (if (= (vec-ref e 1) %DK-EDGE-PROVIDES)
                    (let ((slot (%dk-edge-slot db e)))
                      (if (null? (%dk-package db slot))
                        (vec-set! (%dk-packages db) slot
                                  (vec-build 3 (fn (_ i) (match ((= i 0) (vec-ref e 2)) ((= i 1) (vec-ref e 3)) (#t ())))))
                        ()))
                    ()))
                (vec-ref (%dk-package db (vec-ref d 2)) 2)))
         debs)))

; check_deps's second pass: a package to be put in, not installed, that
; conflicts with one wanted installed ends the run.  busybox tests the new
; package's own version against the conflict's, and so does this.
(def %dk-conflicts!
  (fn (_ db debs)
    (map (fn (_ d)
           (let ((p (vec-ref d 2)))
             (if (string=? (%dk-word db (%dk-status-of-package db p) 3) "installed") ()
               (map (fn (_ e)
                      (if (= (vec-ref e 1) %DK-EDGE-CONFLICTS)
                        (let ((q (%dk-edge-slot db e)))
                          (if (if (null? (%dk-package db q)) #f
                                (let ((s (%dk-status-of-package db q)))
                                  (if (null? (%dk-status db s)) #f
                                    (if (string=? (%dk-word db s 1) "install")
                                      (%dk-test-version db (vec-ref (%dk-package db p) 1) (vec-ref e 3) (vec-ref e 0))
                                      #f))))
                            (%dk-die (%str-concat (list "package " (%dk-package-name db p)
                                                        " conflicts with " (%dk-str db (vec-ref e 2)))))
                            ()))
                        ()))
                    (vec-ref (%dk-package db p) 2)))))
         debs)))

; EDGE's dependency met by the package it names, or else by one providing it
(def %dk-met?
  (fn (_ db e)
    (def type (vec-ref e 1))
    (def p (%dk-edge-slot db e))
    (def by-name (if (null? (%dk-package db p)) #f (%dk-satisfies? db p type)))
    (def providers
      (fn (self from)
        (let ((q (%dk-provider db (vec-ref e 2) from)))
          (if (< q 0) #f (if (%dk-satisfies? db q type) #t (self q))))))
    (if by-name #t (providers -1))))

; LIST past its first N
(def %dk-drop (fn (self l n) (if (if (> n 0) (pair? l) #f) (self (rest l) (- n 1)) l)))

; the dependencies of package NODE, each met or the run ended, as check_deps
; walks them: an OR edge opens a run of alternatives, the first met passes
; over the rest.  busybox describes the status in slot 0 when one alone is
; not met, and so does this.
(def %dk-node-deps!
  (fn (_ db node)
    (def pre (fn (_ e) (if (= (vec-ref e 1) %DK-EDGE-PRE-DEPENDS) "pre-" "")))
    (def go
      (fn (self es alts root)
        (if (null? es) ()
          (let ((e (first es)) (type (vec-ref (first es) 1)))
            (if (if (= type 2) #t (= type 4)) (self (rest es) (vec-ref e 3) e)
              (let ((alts (if (= alts 0) 1 alts)) (root (if (= alts 0) () root)))
                (if (not (if (= type %DK-EDGE-PRE-DEPENDS) #t (= type %DK-EDGE-DEPENDS))) (self (rest es) alts root)
                  (do (if (if (null? root) #f (not (= type (- (vec-ref root 1) 1))))
                        (%dk-die (%str-concat (list "fatal error, package dependencies corrupt: "
                                                    (cu-int->str type) " != " (cu-int->str (vec-ref root 1)) " - 1")))
                        ())
                      (let ((met (%dk-met? db e)) (left (- alts 1)))
                        (match
                          ((if (not met) (= left 0) #f)
                            (%dk-die (%str-concat
                                       (list "package " (%dk-str db (vec-ref node 0)) " " (pre e) "depends on "
                                             (if (null? root) (%dk-str db (vec-ref e 2)) (%dk-str db (vec-ref root 2)))
                                             ", which "
                                             (if (null? root) (%dk-describe db 0) "cannot be satisfied")))))
                          ((if met (> left 0) #f) (self (%dk-drop (rest es) left) 0 root))
                          (#t (self (rest es) left root))))))))))))
    (go (vec-ref node 2) 0 ())))

; check_deps: the packages to be put in checked, then every package wanted
; installed, in slot order
(def %dk-check-deps!
  (fn (_ db debs)
    (def t (%dk-packages db))
    (def go
      (fn (self i)
        (if (>= i %DK-PACKAGE-PRIME) ()
          (do (let ((node (vec-ref t i)))
                (if (null? node) ()
                  (let ((s (%dk-status-slot db (%dk-str db (vec-ref node 0)))))
                    (if (null? (%dk-status db s)) ()
                      (if (string=? (%dk-word db s 1) "install") (%dk-node-deps! db node) ())))))
              (self (+ i 1))))))
    (do (%dk-provides! db debs) (%dk-conflicts! db debs) (go 0))))

; --- a .deb -------------------------------------------------------------------------------

(def %dk-control-members (list "control.tar" "control.tar.gz" "control.tar.bz2" "control.tar.xz"))
(def %dk-data-members (list "data.tar" "data.tar.gz" "data.tar.bz2" "data.tar.lzma" "data.tar.xz"))

; the control files unpack_package takes from a package
(def %dk-control-files
  (list "preinst" "postinst" "prerm" "postrm" "list" "md5sums" "shlibs" "conffiles" "config" "templates"))

(def %dk-info "/var/lib/dpkg/info/")
(def %dk-info-file (fn (_ pkg kind) (%str-concat (list %dk-info pkg "." kind))))

; FILE's MEMBERS, each sub-archive's members handed to EACH
(def %dk-read-deb
  (fn (_ file members each)
    (def fd
      (let ((f (file-open-or-err file-open-read file)))
        (if (Err err? f) (%dk-die (%str-concat (list "can't open '" file "': " (file-err-text f)))) f)))
    (do (tar-resolve!)
        (guard (e (do (file-close fd) (error e)))
          (deb-members "dpkg" fd file members (fn (_ src) (tar-sub-each "dpkg" src each))))
        (file-close fd))))

; FILE's control file, as data_extract_to_buffer reads it: the last member
; named ./control, up to a NUL; nil where there is none
(def %dk-control-text
  (fn (_ file)
    (def got (list ()))
    (do (%dk-read-deb file %dk-control-members
          (fn (_ m rd)
            (if (cu-glob? "./control" (tm-name m))
              (let ((buf (str-make-raw (tm-size m))))
                (do (tar-fill! rd buf 0 (tm-size m)) (set-first! got (tar-field buf 0 (tm-size m)))))
              (tar-skip! rd (tm-size m)))))
        (first got))))

; NAME with every leading / gone, then every leading ./ and ../, as
; data_extract_all_prefix takes them off
(def %dk-unprefixed
  (fn (_ n)
    (def slashes (fn (self i) (if (= (%dk-at n i) 47) (self (+ i 1)) i)))
    (def dots
      (fn (self i)
        (if (not (= (%dk-at n i) 46)) i
          (let ((j (if (= (%dk-at n (+ i 1)) 46) (+ i 1) i)))
            (if (= (%dk-at n (+ j 1)) 47) (self (+ j 2)) j)))))
    (let ((i (dots (slashes 0)))) (substring n i (byte-len n)))))

; member M made as NAME under PREFIX, its data read from RD, the old file
; removed first; the name it was made as, .dpkg-new left off, as
; data_extract_all_prefix leaves it
(def %dk-made!
  (fn (_ name m rd prefix)
    (def tail (%dk-unprefixed name))
    (if (= (byte-len tail) 0) (do (tar-skip! rd (tm-size m)) name)
      (let ((dst (string-append prefix tail)))
        (do (tar-sub-make! m rd dst #t)
            (if (cu-glob? "*.dpkg-new" dst) (substring dst 0 (- (byte-len dst) 9)) dst))))))

; filter_rename_config: NAME, or NAME.dpkg-new where it is a configuration
; file already there whose MD5 line the lists do not hold
(def %dk-config-name
  (fn (_ name conf)
    (def at (substring name 1 (byte-len name)))
    (def listed? (fn (_ s) (pair? (filter (fn (_ p) (cu-glob? p s)) conf))))
    (if (not (listed? at)) name
      (let ((fd (file-open-or-err file-open-read at)))
        (if (Err err? fd) name
          (do (file-close fd)
              (if (listed? (%str-concat (list (cu-md5 (guard (e "") (file-read-all at))) "  " at))) name
                (do (file-write 1 (%str-concat (list "Warning: Creating " at " as " at ".dpkg-new\n")))
                    (string-append name ".dpkg-new")))))))))

; --- the scripts and the files ------------------------------------------------------------

; the lines of PATH, as create_list reads them; nil where it cannot be read
(def %dk-lines
  (fn (_ path)
    (let ((s (guard (e ()) (file-read-all path))))
      (if (null? s) () (%dk-tokens-kept s)))))

; S's lines, an empty one kept, the newline that ends the last left off
(def %dk-tokens-kept
  (fn (_ s)
    (def n (byte-len s))
    (def go
      (fn (self i start acc)
        (match
          ((>= i n) (reverse (if (> i start) (pair (substring s start i) acc) acc)))
          ((= (%dk-b s i) 10) (self (+ i 1) (+ i 1) (pair (substring s start i) acc)))
          (#t (self (+ i 1) start acc)))))
    (go 0 0 ())))

; system(3) on PATH: its wait status as system answers it
(def %dk-system
  (fn (_ path)
    (def signals! (fn (_ how) (do (sys-signal 2 how) (sys-signal 3 how))))
    (signals! (Sys sig-ign))
    (def pid (sys-fork))
    (if (= pid 0)
      (do (signals! (Sys sig-dfl))
          (cu-stdin-to-command!)
          (sys-exec-or-err "/bin/sh" (list "-c" path))
          (sys-exit 127))
      (let ((st (sys-wait-status pid)))
        (do (signals! (Sys sig-dfl))
            (if (> (rest st) 0) (rest st) (* (first st) 256)))))))

; run_package_script_or_die: PKG's script KIND run where it is there
(def %dk-script!
  (fn (_ pkg kind)
    (def path (%dk-info-file pkg kind))
    (if (not (file-exists? path)) ()
      (let ((r (%dk-system path)))
        (if (= r 0) ()
          (%dk-die (%str-concat (list kind " failed, exit code " (cu-int->str r)))))))))

; is_builtin_exclude: NAME is a directory dpkg never removes
(def %dk-kept-dir?
  (fn (_ name)
    (def in? (fn (_ s ws) (pair? (filter (fn (_ w) (string=? w s)) ws))))
    (if (not (= (%dk-at name 0) 47)) #f
      (let ((r (substring name 1 (byte-len name))))
        (if (in? r (list "." "etc" "opt" "srv" "var" "var/lib")) #t
          (let ((r (if (%dk-starts? r "usr/") (substring r 4 (byte-len r)) r)))
            (let ((r (if (%dk-starts? r "local/") (substring r 6 (byte-len r)) r)))
              (in? r (list "bin" "lib" "lib32" "lib64" "sbin")))))))))

(def %dk-starts?
  (fn (_ s p) (if (>= (byte-len s) (byte-len p)) (string=? (substring s 0 (byte-len p)) p) #f)))

; remove_file_array: each of NAMES not kept or in EXCLUDE removed, a
; directory by rmdir; whether one was
(def %dk-remove-names!
  (fn (_ names exclude)
    (def one
      (fn (_ n)
        (if (if (%dk-kept-dir? n) #t (pair? (filter (fn (_ x) (string=? x n)) exclude))) #f
          (let ((type (file-lstat-file-type n)))
            (match
              ((eq? type (lit none)) #f)
              ((eq? type (lit dir)) (guard (e #f) (do (file-rmdir n) #t)))
              (#t (guard (e #f) (do (file-unlink n) #t))))))))
    (pair? (filter (fn (_ r) r) (map one names)))))

; every control file of PKG
(def %dk-all-control (fn (_ pkg) (map (fn (_ k) (%dk-info-file pkg k)) %dk-control-files)))

; NAMES removed but those in EXCLUDE, in passes until one removes nothing: a
; directory goes once it is empty
(def %dk-remove-listed!
  (fn (self names exclude) (if (%dk-remove-names! names exclude) (self names exclude) ())))

; remove_package: the files of the package in slot P gone, its
; configuration files kept, its status config-files
(def %dk-remove!
  (fn (_ db p noisy)
    (def name (%dk-package-name db p))
    (def s (%dk-status-slot db name))
    (def list-file (%dk-info-file name "list"))
    (def conf-file (%dk-info-file name "conffiles"))
    (do (if noisy (file-write 1 (%str-concat (list "Removing " name " (" (%dk-package-version db p) ")...\n"))) ())
        (%dk-script! name "prerm")
        (%dk-remove-listed! (%dk-lines list-file) (%dk-lines conf-file))
        (%dk-remove-names! (%dk-all-control name) (list conf-file (%dk-info-file name "postrm")))
        (guard (e ()) (file-rename conf-file list-file))
        (%dk-set-status! db s "config-files" 3))))

; purge_package: every file of the package in slot P gone, its configuration
; files too, its postrm run and removed last, its status not-installed
(def %dk-purge!
  (fn (_ db p)
    (def name (%dk-package-name db p))
    (def control (%dk-all-control name))
    (do (file-write 1 (%str-concat (list "Purging " name " (" (%dk-package-version db p) ")...\n")))
        (%dk-script! name "prerm")
        (%dk-remove-listed! (%dk-lines (%dk-info-file name "list")) ())
        (%dk-remove-names! control (list (%dk-info-file name "postrm")))
        (%dk-script! name "postrm")
        (%dk-remove-names! control ())
        (%dk-set-status! db (%dk-status-slot db name) "not-installed" 3))))

; --- putting a package in -----------------------------------------------------------------

; unpack_package: the package DEB names unpacked over the one installed, if
; there is one, its scripts run and its files listed; its status unpacked
(def %dk-unpack!
  (fn (_ db deb confold confnew)
    (def file (vec-ref deb 1))
    (def name (%dk-package-name db (vec-ref deb 2)))
    (def s (%dk-status-slot db name))
    (def old (first (%dk-status db s)))
    (def conf (list ()))
    (def add-conf! (fn (_ kind) (set-first! conf (append (%dk-lines (%dk-info-file name kind)) (first conf)))))
    (def passed (list ()))
    (do (if (string=? (%dk-word db s 3) "installed")
          (do (file-write 1 (%str-concat (list "Preparing to replace " name " " (%dk-package-version db old)
                                               " (using " file ")...\n")))
              (if confold () (add-conf! "md5sums"))
              (%dk-remove! db old #f))
          (file-write 1 (%str-concat (list "Unpacking " name " (from " file ")...\n"))))
        (%dk-read-deb file %dk-control-members
          (fn (_ m rd)
            (if (pair? (filter (fn (_ k) (cu-glob? (string-append "./" k) (tm-name m))) %dk-control-files))
              (%dk-made! (tm-name m) m rd (%dk-info-file name ""))
              (tar-skip! rd (tm-size m)))))
        (%dk-script! name "preinst")
        (if confnew () (add-conf! "conffiles"))
        (%dk-read-deb file %dk-data-members
          (fn (_ m rd)
            (set-first! passed
              (pair (%dk-made! (%dk-config-name (tm-name m) (first conf)) m rd "/") (first passed)))))
        (let ((path (%dk-info-file name "list")))
          (let ((fd (file-open-or-err file-open-write path)))
            (if (Err err? fd) (%dk-die (%str-concat (list "can't open '" path "': " (file-err-text fd))))
              (do (map (fn (_ n) (file-write fd (string-append n "\n"))) (reverse (first passed)))
                  (file-close fd)))))
        (%dk-set-status! db s "install" 1)
        (%dk-set-status! db s "unpacked" 3))))

; configure_package: the package DEB names set up, its postinst run; its
; status installed
(def %dk-configure!
  (fn (_ db deb)
    (def p (vec-ref deb 2))
    (def s (%dk-status-of-package db p))
    (do (file-write 1 (%str-concat (list "Setting up " (%dk-package-name db p) " ("
                                         (%dk-package-version db p) ")...\n")))
        (%dk-script! (%dk-package-name db p) "postinst")
        (%dk-set-status! db s "install" 1)
        (%dk-set-status! db s "installed" 3))))

; --- writing the status file --------------------------------------------------------------

; write_buffer_no_status: TEXT's fields but its Status, one a line
(def %dk-no-status
  (fn (_ text)
    (def n (if (null? text) 0 (byte-len text)))
    (def go
      (fn (self at acc)
        (if (null? text) acc
          (let ((f (%dk-field text at)))
            (if (null? (first f)) acc
              (self (+ at (rest (rest f)))
                    (if (string=? (first f) "Status") acc
                      (pair (%str-concat (list (first f) ": " (first (rest f)) "\n")) acc))))))))
    (%str-concat (reverse (go 0 ())))))

; a package's stanza written from its control TEXT with the status in slot
; S, its want flag made ok
(def %dk-put-control!
  (fn (_ db put s text)
    (do (put (%dk-no-status text))
        (%dk-set-status! db s "ok" 2)
        (put "Status: " (%dk-str db (rest (%dk-status db s))) "\n\n"))))

; each field of TEXT from the offset in the cell AT on, the offset run on
; past each, to the stanza's end
(def %dk-fields!
  (fn (_ text at each)
    (def go
      (fn (self)
        (let ((f (%dk-field text (first at))))
          (do (set-first! at (+ (first at) (rest (rest f))))
              (if (null? (first f)) () (do (each (first f) (first (rest f))) (self)))))))
    (go)))

; the stanza TEXT of the package NAME, its status in slot S changed to NOW,
; written as busybox writes it
(def %dk-put-changed!
  (fn (_ db put debs at text name s now)
    (def state (%dk-word db s 3))
    (match
      ((if (string=? state "installed") #t (string=? state "unpacked"))
        (let ((d (filter (fn (_ d) (string=? name (%dk-package-name db (vec-ref d 2)))) debs)))
          (if (null? d)
            (%dk-die (%str-concat (list "ALERT: cannot find a control file, your status file may be broken, status may be incorrect for " name)))
            (%dk-put-control! db put s (vec-ref (first d) 0)))))
      ((string=? state "not-installed")
        (do (put "Package: " name "\n" "Status: " now "\n")
            (%dk-fields! text at (fn (_ n v) (if (if (string=? n "Priority") #t (string=? n "Section"))
                                                (put n ": " v "\n") ())))
            (put "\n")))
      ((string=? state "config-files")
        (do (%dk-fields! text at (fn (_ n v) (if (string=? n "Status") (put "Status: " now "\n") (put n ": " v "\n"))))
            (put "\n")))
      (#t (put text "\n\n")))))

; the status file's stanza TEXT written again
(def %dk-put-stanza!
  (fn (_ db put debs at text)
    (def name (%dk-after text "Package:"))
    (if (null? name) ()
      (let ((from (let ((v (%dk-status-of text))) (if (null? v) "" v)))
            (s (%dk-status-slot db name)))
        (let ((now (if (null? (%dk-status db s)) () (%dk-str db (rest (%dk-status db s))))))
          (if (if (null? now) #t (string=? from now)) (put text "\n\n")
            (%dk-put-changed! db put debs at text name s now)))))))

; write_status_file: the status file written again, each package whose
; status changed written as busybox writes it, the packages new to it after,
; then put in place of the old, which is kept as status.udeb.bak.  The
; offset busybox reads a stanza's fields from runs on from one stanza it
; rewrites to the next, and so does this; past a stanza's end there is no
; field.
(def %dk-write-status!
  (fn (_ db debs)
    (def new-file "/var/lib/dpkg/status.udeb")
    (def out
      (let ((f (file-open-or-err file-open-write new-file)))
        (if (Err err? f) (%dk-die (%str-concat (list "can't open '" new-file "': " (file-err-text f)))) f)))
    (def put (fn (_ . ss) (file-write out (%str-concat ss))))
    (def at (list 0))
    (do (guard (e (do (file-close out) (error e)))
          (%dk-stanzas (fn (_ text) (%dk-put-stanza! db put debs at text))))
        (map (fn (_ d)
               (let ((s (%dk-status-of-package db (vec-ref d 2))))
                 (if (string=? (%dk-word db s 2) "reinstreq") (%dk-put-control! db put s (vec-ref d 0)) ())))
             debs)
        (file-close out)
        (if (eq? (file-lstat-file-type %dk-status-file) (lit none))
          (file-write 2 "dpkg: no status file found, creating new one\n")
          (if (guard (e #f) (do (file-rename %dk-status-file "/var/lib/dpkg/status.udeb.bak") #t)) ()
            (%dk-die "can't create backup status file")))
        (guard (e (%dk-die (%str-concat (list "can't move '" new-file "' to '" %dk-status-file "': " (file-err-text e)))))
          (file-rename new-file %dk-status-file)))))

; --- the packages named ---------------------------------------------------------------------

; the package of the .deb FILE put among the packages, its status made one
; to be put in: (CONTROL FILE PACKAGE), or nil where its control file names
; no version
(def %dk-deb!
  (fn (_ db file)
    (def text (%dk-control-text file))
    (def p (if (null? text) (%dk-die "can't extract control file") (%dk-fill db text)))
    (if (= p -1)
      (do (file-write 2 (%str-concat (list "dpkg: invalid control file in " file "\n"))) ())
      (let ((s (%dk-status-of-package db p)))
        (do (if (if (null? (%dk-status db s)) #t (= (rest (%dk-status db s)) 0))
              (vec-set! (%dk-statuses db) s (pair p (%dk-name db "install reinstreq not-installed")))
              (do (%dk-set-status! db s "install" 1) (%dk-set-status! db s "reinstreq" 2)))
            (vec-build 3 (fn (_ i) (match ((= i 0) text) ((= i 1) file) (#t p)))))))))

; the installed package named NAME, as (() () PACKAGE)
(def %dk-installed
  (fn (_ db name)
    (def p (%dk-package-slot db (%dk-name db name) (%dk-name db "ANY") %DK-VER-ANY))
    (if (null? (%dk-package db p)) (%dk-die (%str-concat (list "package " name " is uninstalled or unknown")))
      (vec-build 3 (fn (_ i) (if (= i 2) p ()))))))

; the package named NAME, wanted gone: its want flag made WANT, or the run
; ended where its state is one of GONE, said as already DONE
(def %dk-unwanted!
  (fn (_ db name want gone done)
    (def d (%dk-installed db name))
    (def s (%dk-status-of-package db (vec-ref d 2)))
    (def state (%dk-word db s 3))
    (if (pair? (filter (fn (_ g) (string=? g state)) gone))
      (%dk-die (%str-concat (list (%dk-package-name db (vec-ref d 2)) " is already " done)))
      (do (%dk-set-status! db s want 1) d))))

; -i, -u, -C, -r or -P on the OPS named
(def %dk-act
  (fn (_ db cmd ops depends confold confnew)
    (def debs
      (filter (fn (_ d) (not (null? d)))
        (map (fn (_ op)
               (match
                 ((eq? cmd (lit configure)) (%dk-installed db op))
                 ((eq? cmd (lit remove))
                   (%dk-unwanted! db op "deinstall" (list "not-installed" "config-files") "removed"))
                 ((eq? cmd (lit purge)) (%dk-unwanted! db op "purge" (list "not-installed") "purged"))
                 (#t (%dk-deb! db op))))
             ops)))
    (do (if (null? debs) (%dk-die "no package files specified") ())
        (if depends () (%dk-check-deps! db debs))
        (map (fn (_ d)
               (match
                 ((eq? cmd (lit configure)) (%dk-configure! db d))
                 ((eq? cmd (lit remove)) (%dk-remove! db (vec-ref d 2) #t))
                 ((eq? cmd (lit purge)) (%dk-purge! db (vec-ref d 2)))
                 (#t (%dk-unpack! db d confold confnew))))
             debs)
        (if (eq? cmd (lit install)) (map (fn (_ d) (%dk-configure! db d)) debs) ())
        (%dk-write-status! db debs)
        0)))

; --- the run ----------------------------------------------------------------------------

; dpkg -l [PATTERN], -i or -u FILE..., --configure, -r or -P PACKAGE...
(def cu-dpkg
  (fn (_ argv stdin-thunk)
    (%dk-guarded
      (fn (_)
        (let ((o (cu-opts "dpkg" argv)))
          (let ((on (fn (_ a b) (if (Opts on? o a) #t (Opts on? o b)))))
            (let ((force (let ((f (Opts value o "-F"))) (if (null? f) (Opts value o "--force") f)))
                  (cmds (filter (fn (_ c) (on (first (rest c)) (rest (rest c))))
                                (list (pair (lit list) (pair "-l" "--list"))
                                      (pair (lit install) (pair "-i" "--install"))
                                      (pair (lit unpack) (pair "-u" "--unpack"))
                                      (pair (lit configure) (pair "-C" "--configure"))
                                      (pair (lit remove) (pair "-r" "--remove"))
                                      (pair (lit purge) (pair "-P" "--purge")))))
                  (ops (Opts operands o)))
              (match
                ((if (null? force) #f
                   (not (pair? (filter (fn (_ w) (string=? w force)) (list "depends" "confnew" "confold")))))
                  (cu-usage "dpkg"))
                ((not (= (length cmds) 1)) (cu-usage "dpkg"))
                (#t
                  (let ((db (%dk-tables)) (cmd (first (first cmds)))
                        (forced (fn (_ w long) (if (Opts on? o long) #t (if (null? force) #f (string=? force w))))))
                    (do (%dk-index db)
                        (if (eq? cmd (lit list))
                          (do (%dk-list db (if (null? ops) () (first ops))) 0)
                          (%dk-act db cmd ops (forced "depends" "--force-depends")
                                   (forced "confold" "--force-confold") (forced "confnew" "--force-confnew"))))))))))))))

(provide coreutils/dpkg cu-dpkg)
