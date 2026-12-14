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
; and the step of the whole sum.  A field
; whose value is empty at the very end of a stanza, which busybox reads past
; the end of its buffer, ends the stanza here.

(module coreutils/dpkg)

(import coreutils/cli cu-opts cu-usage)
(import coreutils/find cu-glob?)
(import coreutils/prims bit-and bit-or byte-at byte-len cu-err-label file-close
  file-err-text file-open-or-err file-open-read file-write filter length reverse
  string-append string=? substring vec-make vec-ref vec-set!)
(import coreutils/text cu-fd-chunks cu-pad-right cu-run-text)

; the run ends: MSG said under dpkg's name, and the status 1
(def %dk-die (fn (_ msg) (Err raise (lit dpkg) (string-append "dpkg: " msg) ())))

; THUNK's status, or 1 where it ended the run, its message said
(def %dk-guarded
  (fn (_ thunk)
    (guard (e (if (eq? (cu-err-label e) (lit dpkg))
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

; S's Status value: from past "Status:", its blanks skipped, to the line's end
(def %dk-status-of
  (fn (_ s)
    (def n (byte-len s))
    (def find
      (fn (self i)
        (match
          ((> (+ i 7) n) -1)
          ((string=? (substring s i (+ i 7)) "Status:") i)
          (#t (self (+ i 1))))))
    (let ((i (find 0)))
      (if (< i 0) ()
        (let ((v (+ (+ i 7) (%dk-span s (+ i 7) " \n\t"))))
          (substring s v (+ v (%dk-cspan s v "\n"))))))))

; --- the status file ------------------------------------------------------------------

; the place of the first blank line's two newlines in S from I, or -1
(def %dk-blank-line
  (fn (_ s i)
    (def n (byte-len s))
    (def go (fn (self k) (if (>= (+ k 1) n) -1 (if (if (= (%dk-b s k) 10) (= (%dk-b s (+ k 1)) 10) #f) k (self (+ k 1))))))
    (go i)))

; index_status_file: each stanza of the status file, read as it comes, put
; in the tables with its status
(def %dk-index
  (fn (_ db)
    (def fd (file-open-or-err file-open-read %dk-status-file))
    (def one
      (fn (_ s)
        (let ((p (%dk-fill db s)))
          (if (= p -1) ()
            (let ((status (let ((v (%dk-status-of s))) (if (null? v) 0 (%dk-name db v)))))
              (vec-set! (%dk-statuses db)
                        (%dk-status-slot db (%dk-str db (vec-ref (vec-ref (%dk-packages db) p) 0)))
                        (pair p status)))))))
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

; --- the run ----------------------------------------------------------------------------

; dpkg -l [PATTERN]
(def cu-dpkg
  (fn (_ argv stdin-thunk)
    (%dk-guarded
      (fn (_)
        (let ((o (cu-opts "dpkg" argv)))
          (let ((force (let ((f (Opts value o "-F"))) (if (null? f) (Opts value o "--force") f)))
                (list? (if (Opts on? o "-l") #t (Opts on? o "--list")))
                (ops (Opts operands o)))
            (match
              ((if (null? force) #f
                 (not (pair? (filter (fn (_ w) (string=? w force)) (list "depends" "confnew" "confold")))))
                (cu-usage "dpkg"))
              ((not list?) (cu-usage "dpkg"))
              (#t (let ((db (%dk-tables)))
                    (do (%dk-index db)
                        (%dk-list db (if (null? ops) () (first ops)))
                        0))))))))))

(provide coreutils/dpkg cu-dpkg)
