; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/gzip.x -- gzip, gunzip, zcat, bzip2, bunzip2, bzcat, unlzma, lzcat, lzma, unxz, xzcat, xz, lzop, unlzop, lzopcat
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; busybox's gzip family (archival/gzip.c, bbunzip.c and libarchive's
; unpack_gz_stream), with bzip2, bunzip2 and bzcat on the same frame
; (archival/bzip2.c, bbunzip.c's bunzip2_main and unpack_bz2_stream),
; unlzma and lzcat (bbunzip.c's unlzma_main, unpack_lzma_stream), and unxz
; and xzcat (unxz_main, unpack_xz_stream).  gzip
; writes busybox's header -- no name, mtime 0, OS 3 -- then the data
; deflated, then its CRC and length; bzip2 writes one stream at the block
; size of the lowest -1 to -9 given, 9 when none, -s counting as -2; gunzip
; reads every member in turn, passing over a header's extra field, name,
; comment and CRC, and leaves whatever follows the last member when it is
; not another; bunzip2 reads every stream that follows another the same way;
; unlzma reads one stream and nothing after it; unxz reads every stream,
; zero bytes between them, from the first 0xfd.  A FILE is replaced by
; FILE.gz or FILE.bz2, or FILE.gz (or .tgz) by FILE (or .tar), or FILE.bz2,
; FILE.lzma or FILE.xz by FILE, the new file made with the old one's mode
; and, after gunzip, a header's nonzero mtime; -c writes to standard output
; and keeps the input, -k keeps it, -f replaces an output already there, -t
; only checks.  bzcat is bunzip2 -c, and bzip2 -d or -t is bunzip2; zcat is
; gunzip -c that takes bzip2 and xz data too, and refuses what is none of
; them; lzcat is unlzma -c, and lzma is unlzma that needs -d or -t; xzcat
; and xz are unxz's the same way.
;
; The data goes a piece at a time through x-lang's Deflate, Inflate, Bzip2,
; Bunzip2, Unlzma and Unxz streams, in x, so no C library is wanted (x-os has
; none): no file is read whole.  busybox deflates with code of its own, so
; a gzip file holds the same data but not always the same bytes; a bzip2
; file is byte for byte busybox's.

(module coreutils/gzip)

(import coreutils/cli cu-opts cu-usage)
(import coreutils/prims append byte-at byte-len char->integer cu-err-label
  cu-int->ptr cu-int->str cu-ptr-set! cu-stat-get cu-str->ptr cu-sweep-tick! file-close
  file-err-text file-open-err file-open-wronly file-set-times file-stat-full
  file-unlink file-write filter gz-word-bytes length reverse str-make-raw
  string-append string=? substring sys-close sys-exit sys-fork sys-pipe sys-wait
  vec-build vec-ref vec-set!)
(import coreutils/text cu-fd-chunks cu-pieces cu-run-join)

(import x/codec/deflate)
(import x/codec/inflate)
(import x/codec/crc32)
(import x/codec/bunzip2)
(import x/codec/bzip2)

(def %gz-room 32768)

(import x/core/doors mem-copy)
(def gz-copy mem-copy)
(def gz-at (fn (_ p off) (cu-int->ptr (+ ((prim-ref (lit ptr) (lit ->int)) p) off))))

; the run ends: MSG said under the applet's NAME, and the status 1
(def %gz-die
  (fn (_ name msg) (Err raise (lit gzip) (%str-concat (list name ": " msg)) ())))

; busybox's _and_die: MSG said, status 1, and the run over at once, its
; other names not taken and the output file left as it is
(def %gz-end
  (fn (_ name msg) (Err raise (lit gzip-end) (%str-concat (list name ": " msg)) ())))

(def %gz-say (fn (_ name msg) (file-write 2 (%str-concat (list name ": " msg "\n")))))

; N bytes of BUF written to FD
(def %gz-write!
  (fn (_ fd buf n) (if (> n 0) (File write fd buf n) 0)))

; I as four bytes, low first
(def %gz-le32
  (fn (_ i)
    (bytes->str (list (& i 255) (& (>> i 8) 255) (& (>> i 16) 255) (& (>> i 24) 255)))))

; --- compressing -----------------------------------------------------------------

; A writer of gzip data to FD, in a vector: the deflate stream, the fd, the
; CRC and length of what it has been given, and the piece held back.  busybox's
; header goes out when it is made -- no name, mtime 0, OS 3 (Unix).  A piece is
; held until the next comes or the sink is closed, so the last goes out as the
; stream's final block, as zlib writes it, not an empty final block after it;
; the writer may fill its buffer again, so what is held is a copy.
(def gz-sink
  (fn (_ fd)
    (def head (str-make-raw 10))
    (do (%gz-fill! head (list 31 139 8 0 0 0 0 0 0 3))
        (%gz-write! fd head 10)
        (vec-build 5
          (fn (_ i)
            (match
              ((= i 0) (Deflate stream))
              ((= i 1) fd)
              ((= i 4) (pair "" 0))
              (#t 0)))))))

; N bytes of BUF deflated, FINAL for the last; what comes out written
(def %gz-sink-step!
  (fn (_ k buf n final)
    (let ((r (Deflate feed (vec-ref k 0) buf 0 n final)))
      (%gz-write! (vec-ref k 1) (first r) (first (rest r))))))

; the piece held before deflated, and N bytes of BUF held in its place;
; counted into the CRC and length
(def gz-sink-write!
  (fn (_ k buf n)
    (let ((held (vec-ref k 4)))
      (do (%gz-sink-step! k (first held) (rest held) #f)
          (vec-set! k 4 (%gz-held buf n))
          (vec-set! k 2 (Crc32 update (vec-ref k 2) buf 0 n))
          (vec-set! k 3 (& (+ (vec-ref k 3) n) 0xFFFFFFFF))))))

(def %gz-held
  (fn (_ buf n)
    (let ((r (str-make-raw (if (= n 0) 1 n))))
      (do (if (> n 0) (gz-copy (cu-str->ptr r) (cu-str->ptr buf) n) ()) (pair r n)))))

; the held piece as the stream's end, then the CRC and length
(def gz-sink-close!
  (fn (_ k)
    (let ((held (vec-ref k 4)))
      (do (%gz-sink-step! k (first held) (rest held) #t)
          (%gz-write! (vec-ref k 1) (%gz-le32 (vec-ref k 2)) 4)
          (%gz-write! (vec-ref k 1) (%gz-le32 (vec-ref k 3)) 4)))))

; SRC's pieces deflated to FD as busybox's gzip writes them
(def %gz-pack!
  (fn (_ src fd)
    (def k (gz-sink fd))
    (def feed
      (fn (self)
        (let ((p (src)))
          (match
            ((Err err? p) (error p))
            ((= (rest p) 0) ())
            (#t (do (gz-sink-write! k (first p) (rest p)) (cu-sweep-tick! 0) (self)))))))
    (do (feed)
        (gz-sink-close! k))))

(def %gz-fill!
  (fn (_ buf bytes)
    (def p (cu-str->ptr buf))
    (def go (fn (self i l) (if (null? l) () (do (cu-ptr-set! p i (first l) 1) (self (+ i 1) (rest l))))))
    (go 0 bytes)))

; --- decompressing -----------------------------------------------------------------

; A reader of a piece source, in a vector: the source, the piece, where in it.
(def %gz-reader (fn (_ src) (vec-build 3 (fn (_ i) (if (= i 0) src ())))))

; the piece being read, a fresh one fetched once it is used up; nil at the end
(def %gz-piece
  (fn (self rd)
    (let ((p (vec-ref rd 1)))
      (if (if (null? p) #f (< (vec-ref rd 2) (rest p))) p
        (let ((q ((vec-ref rd 0))))
          (match
            ((Err err? q) (error q))
            ((= (rest q) 0) ())
            (#t (do (vec-set! rd 1 q) (vec-set! rd 2 0) q))))))))

; the next byte, or nil at the end
(def %gz-byte!
  (fn (_ rd)
    (let ((p (%gz-piece rd)))
      (if (null? p) ()
        (let ((at (vec-ref rd 2)))
          (do (vec-set! rd 2 (+ at 1))
              (& (char->integer (byte-at (first p) at)) 255)))))))

; N bytes as a list, or nil when the data ends first
(def %gz-bytes!
  (fn (_ rd n)
    (def go
      (fn (self k acc)
        (if (= k 0) (reverse acc)
          (let ((b (%gz-byte! rd)))
            (if (null? b) () (self (- k 1) (pair b acc)))))))
    (go n ())))

; bytes up to and past a NUL; #f when the data ends first
(def %gz-past-nul!
  (fn (self rd)
    (let ((b (%gz-byte! rd)))
      (match ((null? b) #f) ((= b 0) #t) (#t (self rd))))))

; the four bytes as a number, low first
(def %gz-u32
  (fn (_ l)
    (+ (first l) (* 256 (+ (first (rest l)) (* 256 (+ (first (rest (rest l)))
                                                       (* 256 (first (rest (rest (rest l))))))))))))

; A member's header after its magic, as check_header_gzip reads it: its mtime,
; or #f where it is cut short or names another method.
(def %gz-header!
  (fn (_ rd)
    (def h (%gz-bytes! rd 8))
    (match
      ((null? h) #f)
      ((not (= (first h) 8)) #f)
      (#t
        (let ((flags (first (rest h))))
          (if (%gz-header-rest! rd flags) (%gz-u32 (rest (rest h))) #f))))))

(def %gz-header-rest!
  (fn (_ rd flags)
    (def extra
      (if (= (& flags 4) 0) #t
        (let ((n (%gz-bytes! rd 2)))
          (if (null? n) #f
            (not (null? (%gz-bytes! rd (+ (first n) (* 256 (first (rest n)))))))))))
    (def name (if (if extra (> (& flags 8) 0) #f) (%gz-past-nul! rd) extra))
    (def note (if (if name (> (& flags 16) 0) #f) (%gz-past-nul! rd) name))
    (if (if note (> (& flags 2) 0) #f) (not (null? (%gz-bytes! rd 2))) note)))

; The inflated pieces of SRC's gzip members, as a piece source answers them,
; (TEXT . COUNT) and (TEXT . 0) at the end.  Bad data raises, with busybox's
; words, under NAME.  MTIME holds the last header's mtime.
(def %gz-inflate-pieces
  (fn (_ name src mtime)
    (def st
      (vec-build 10
        (fn (_ i)
          (match
            ((= i 0) (lit start)) ((= i 1) ())
            ((= i 5) (%gz-reader src)) ((= i 6) (str-make-raw %gz-room))
            ((= i 7) name) ((= i 8) mtime) ((= i 9) ())
            (#t 0)))))
    (fn (_) (%gz-next st))))

; An inflation's state, in a vector: the phase (start, body, trailer, next,
; done), the inflate stream, the CRC and length so far, how much of the
; buffer is filled, the reader, the buffer, the name errors go under, the
; mtime cell, and the full buffers ready to hand out.  As busybox's inflate
; does, data goes out a full buffer at a time or at a member's end, so data
; cut short gives none past its last full buffer.
(def %gz-next
  (fn (self st)
    (def phase (vec-ref st 0))
    (def rd (vec-ref st 5))
    (match
      ((not (null? (vec-ref st 9)))
        (let ((p (first (vec-ref st 9)))) (do (vec-set! st 9 (rest (vec-ref st 9))) p)))
      ((eq? phase (lit done)) (pair (vec-ref st 6) 0))
      ((eq? phase (lit body)) (do (%gz-body! st) (self st)))
      ((eq? phase (lit trailer)) (do (%gz-trailer! st) (self st)))
      ((eq? phase (lit start))
        (if (equal? (%gz-bytes! rd 2) (list 31 139)) (do (%gz-member! st) (self st))
          (%gz-bad st "invalid magic")))
      ; after a member: another, or the end, whatever follows left
      (#t
        (if (equal? (%gz-bytes! rd 2) (list 31 139)) (do (%gz-member! st) (self st))
          (do (vec-set! st 0 (lit done)) (self st)))))))

(def %gz-bad (fn (_ st msg) (%gz-die (vec-ref st 7) msg)))

(def %gz-member!
  (fn (_ st)
    (let ((m (%gz-header! (vec-ref st 5))))
      (if (eq? m #f) (%gz-bad st "corrupted data")
        (do (%set-first! (vec-ref st 8) m)
            (vec-set! st 1 (Inflate stream))
            (vec-set! st 2 0) (vec-set! st 3 0)
            (vec-set! st 0 (lit body)))))))

(def %gz-trailer!
  (fn (_ st)
    (let ((t (%gz-bytes! (vec-ref st 5) 8)))
      (match
        ((null? t) (%gz-bad st "corrupted data"))
        ((not (= (%gz-u32 t) (vec-ref st 2))) (%gz-bad st "crc error"))
        ((not (= (%gz-u32 (rest (rest (rest (rest t))))) (vec-ref st 3)))
          (%gz-bad st "incorrect length"))
        (#t (vec-set! st 0 (lit next)))))))

; the buffer's filled bytes queued to hand out, a copy, counted into the CRC
; and length
(def %gz-emit!
  (fn (_ st)
    (let ((n (vec-ref st 4)) (out (vec-ref st 6)))
      (unless (= n 0)
        (let ((copy (str-make-raw n)))
          (do (gz-copy (cu-str->ptr copy) (cu-str->ptr out) n)
              (vec-set! st 2 (Crc32 update (vec-ref st 2) out 0 n))
              (vec-set! st 3 (& (+ (vec-ref st 3) n) 0xFFFFFFFF))
              (vec-set! st 4 0)
              (vec-set! st 9 (append (vec-ref st 9) (list (pair copy n))))))))))

; N bytes of OUT from AT into the buffer, each buffer filled queued
(def %gz-take!
  (fn (self st out at n)
    (unless (= n 0)
      (let ((filled (vec-ref st 4)))
        (let ((k (if (< (- %gz-room filled) n) (- %gz-room filled) n)))
          (do (gz-copy (gz-at (cu-str->ptr (vec-ref st 6)) filled)
                            (gz-at (cu-str->ptr out) at) k)
              (vec-set! st 4 (+ filled k))
              (when (= (vec-ref st 4) %gz-room) (%gz-emit! st))
              (self st out (+ at k) (- n k))))))))

; the reader's next piece through the inflate stream; at the member's end
; the bytes after it go back to the reader, the trailer next
(def %gz-body!
  (fn (_ st)
    (let ((rd (vec-ref st 5)))
      (let ((p (%gz-piece rd)))
        (if (null? p) (%gz-bad st "unexpected end of file")
          (let ((at (vec-ref rd 2)) (z (vec-ref st 1)))
            (let ((r (guard (e (if (eq? (cu-err-label e) (lit value)) (%gz-bad st "corrupted data") (error e)))
                       (Inflate feed z (first p) at (- (rest p) at)))))
              (do (vec-set! rd 2 (rest p))
                  (%gz-take! st (first r) 0 (first (rest r)))
                  (when (Inflate done? z)
                    (let ((left (Inflate rest z)))
                      (do (vec-set! rd 1 (pair (first left) (first (rest left))))
                          (vec-set! rd 2 0)
                          (%gz-emit! st)
                          (vec-set! st 0 (lit trailer)))))))))))))
; SRC's members inflated to FD
(def %gz-unpack!
  (fn (_ name src fd mtime)
    (def pieces (%gz-inflate-pieces name src mtime))
    (def go
      (fn (self)
        (let ((p (pieces)))
          (if (= (rest p) 0) () (do (%gz-write! fd (first p) (rest p)) (cu-sweep-tick! 0) (self))))))
    (go)))

; --- bzip2 ------------------------------------------------------------------------

(def %bz-magic "BZ")

; busybox's words for a bad stream, from the kind the codec names in D: a
; stream cut short, no "h" and size digit or no block magic, a randomised
; block, a CRC, or other bad data, as unpack_bz2_stream's codes go
(def %bz-why
  (fn (_ d)
    (def kind
      ((fn (self l) (if (null? l) () (if (eq? (first (first l)) (lit bunzip)) (rest (first l)) (self (rest l))))) d))
    (match
      (((fn (self l) (if (null? l) #f (if (eq? (first (first l)) (lit short)) #t (self (rest l))))) d)
        "bunzip error -3")
      ((eq? kind (lit header)) "bunzip error -2")
      ((eq? kind (lit obsolete)) "bunzip error -7")
      ((eq? kind (lit crc)) "CRC error")
      (#t "bunzip error -5"))))

; busybox's bunzip2 writes a stream's bytes 4096 at a time and what is left
; at its end; a stream that goes bad loses the bytes short of 4096
(def %bz-room 4096)

; N bytes of BUF from AT into HOLD, (BUF . COUNT), each time it fills
; written to FD
(def %bz-take!
  (fn (self hold fd buf at n)
    (unless (= n 0)
      (let ((filled (rest hold)))
        (let ((k (if (< (- %bz-room filled) n) (- %bz-room filled) n)))
          (do (gz-copy (gz-at (cu-str->ptr (first hold)) filled) (gz-at (cu-str->ptr buf) at) k)
              (%set-rest! hold (+ filled k))
              (when (= (rest hold) %bz-room)
                (do (%gz-write! fd (first hold) %bz-room) (%set-rest! hold 0)))
              (self hold fd buf (+ at k) (- n k))))))))

; One stream, its "BZ" read already, decoded from the reader to FD a block at
; a time; the bytes after its end go back to the reader.  A block whose CRC
; is wrong ends the stream, as a CRC error.
(def %bz-stream!
  (fn (_ name rd fd)
    (def z (Bunzip2 stream))
    (def hold (pair (str-make-raw %bz-room) 0))
    (def out (fn (_ r) (%bz-take! hold fd (first r) 0 (first (rest r)))))
    (def go
      (fn (self)
        (unless (Bunzip2 done? z)
          (let ((p (%gz-piece rd)))
            (if (null? p) (out (Bunzip2 finish z))
              (let ((at (vec-ref rd 2)))
                (do (vec-set! rd 2 (rest p))
                    (out (Bunzip2 feed z (first p) at (- (rest p) at)))
                    (cu-sweep-tick! 0)
                    (self))))))))
    (do (guard (e (if (eq? (cu-err-label e) (lit value)) (%gz-die name (%bz-why (e data))) (error e)))
          (do (out (Bunzip2 feed z %bz-magic 0 2)) (go)))
        (unless (Bunzip2 ok? z) (%gz-die name "CRC error"))
        (%gz-write! fd (first hold) (rest hold))
        (let ((left (Bunzip2 rest z)))
          (do (vec-set! rd 1 (pair (first left) (first (rest left)))) (vec-set! rd 2 0))))))

; SRC's streams decoded to FD, as unpack_bz2_stream reads them: the first
; must begin "BZ", and after each another is read when "BZ" follows; what
; follows otherwise is left.
(def %bz-unpack!
  (fn (_ name src fd)
    (def rd (%gz-reader src))
    (def go
      (fn (self first?)
        (if (equal? (%gz-bytes! rd 2) (list 66 90))
          (do (%bz-stream! name rd fd) (self #f))
          (if first? (%gz-die name "invalid magic") ()))))
    (go #t)))

; SRC's pieces as one bzip2 stream to FD at LEVEL, as busybox's bzip2 writes
; them: each piece fed as it comes, and an empty last piece writes the rest
(def %bz-pack!
  (fn (_ src fd level)
    (def z (Bzip2 stream level))
    (def put
      (fn (_ buf n final)
        (let ((r (Bzip2 feed z buf 0 n final)))
          (%gz-write! fd (first r) (first (rest r))))))
    (def feed
      (fn (self)
        (let ((p (src)))
          (match
            ((Err err? p) (error p))
            ((= (rest p) 0) ())
            (#t (do (put (first p) (rest p) #f) (cu-sweep-tick! 0) (self)))))))
    (do (feed)
        (put "" 0 #t))))

; --- lzop -------------------------------------------------------------------------

; SRC packed to FD as lzop.c's do_lzo_compress writes it.  HOW is the level
; (1 for LZO1X-1(15), 3 for LZO1X-1, high for -7 to -9), whether the blocks
; carry their checksums (not -F), and whether a compressed block carries
; its own too (-C).  -7 to -9 are busybox's die, said before the header,
; with the output file already made.
(def %lzo-pack!
  (fn (_ name src fd how)
    (import x/codec/lzo)
    (when (eq? (first how) (lit high)) (%gz-end name "high compression not compiled in"))
    (def z (Lzo stream (first how) (first (rest how)) (first (rest (rest how)))))
    (def put
      (fn (_ buf n final)
        (let ((r (Lzo feed z buf 0 n final)))
          (%gz-write! fd (first r) (first (rest r))))))
    (def feed
      (fn (self)
        (let ((p (src)))
          (match
            ((Err err? p) (error p))
            ((= (rest p) 0) ())
            (#t (do (put (first p) (rest p) #f) (cu-sweep-tick! 0) (self)))))))
    (do (feed)
        (put "" 0 #t))))

; lzop_main's level: -1 is LZO1X-1(15), any of -7 to -9 is refused whatever
; else is given, and the rest, -2 to -6 or none, LZO1X-1
(def %lzo-level
  (fn (_ o)
    (match
      ((if (Opts on? o "-7") #t (%gz-on? o "-8" "-9")) (lit high))
      ((Opts on? o "-1") 1)
      (#t 3))))

; --- lzma -------------------------------------------------------------------------

; What the codec's data D holds under KEY, or nil
(def %lz-at
  (fn (self key d)
    (if (null? d) ()
      (if (if (pair? (first d)) (eq? (first (first d)) key) #f) (rest (first d)) (self key (rest d))))))

; busybox's buffer is the window, written to FD each time it fills and what
; is in it at the stream's end.  HOLD is a vector: the region, how much of
; it is filled, the window's size, and the region's size, which grows
; towards the window's as the bytes come rather than taking it whole.
(def %lz-hold
  (fn (_ room)
    (def cap (if (< room 4096) room 4096))
    (vec-build 4 (fn (_ i) (match ((= i 0) (str-make-raw cap)) ((= i 1) 0) ((= i 2) room) (#t cap))))))

(def %lz-room!
  (fn (_ hold need)
    (when (< (vec-ref hold 3) need)
      (let ((cap ((fn (self c) (if (< c need) (self (* c 2)) c)) (* 2 (vec-ref hold 3)))))
        (let ((cap (if (< (vec-ref hold 2) cap) (vec-ref hold 2) cap)))
          (let ((r (str-make-raw cap)) (filled (vec-ref hold 1)))
            (do (if (> filled 0) (gz-copy (cu-str->ptr r) (cu-str->ptr (vec-ref hold 0)) filled) ())
                (vec-set! hold 0 r)
                (vec-set! hold 3 cap))))))))

; N bytes of BUF from AT into HOLD, each window it fills written to FD
(def %lz-take!
  (fn (self hold fd buf at n)
    (unless (= n 0)
      (let ((filled (vec-ref hold 1)) (room (vec-ref hold 2)))
        (let ((k (if (< (- room filled) n) (- room filled) n)))
          (do (%lz-room! hold (+ filled k))
              (gz-copy (gz-at (cu-str->ptr (vec-ref hold 0)) filled) (gz-at (cu-str->ptr buf) at) k)
              (vec-set! hold 1 (+ filled k))
              (when (= (vec-ref hold 1) room)
                (do (%gz-write! fd (vec-ref hold 0) room) (vec-set! hold 1 0)))
              (self hold fd buf (+ at k) (- n k))))))))

; SRC's stream decoded to FD, as unpack_lzma_stream reads it: a header of
; 13 bytes whose first is under 225, or "bad lzma header", then the data a
; piece at a time.  One stream is the whole of it: what follows is not
; read.  Data cut short is busybox's read dying, which ends the run and
; leaves the output as it is; other bad data is "corrupted data".  Neither
; writes the window's last bytes.
(def %lz-unpack!
  (fn (_ name src fd)
    (import x/codec/unlzma)
    (def rd (%gz-reader src))
    (def head (%gz-bytes! rd 13))
    (when (if (null? head) #t (>= (first head) 225)) (%gz-die name "bad lzma header"))
    (def hold (%lz-hold (let ((d (%gz-u32 (rest head)))) (if (= d 0) 1 d))))
    (def z (Unlzma stream))
    (def out (fn (_ r) (%lz-take! hold fd (first r) 0 (first (rest r)))))
    (def go
      (fn (self)
        (unless (Unlzma done? z)
          (let ((p (%gz-piece rd)))
            (if (null? p) (out (Unlzma finish z))
              (let ((at (vec-ref rd 2)))
                (do (vec-set! rd 2 (rest p))
                    (out (Unlzma feed z (first p) at (- (rest p) at)))
                    (cu-sweep-tick! 0)
                    (self))))))))
    (def hb (str-make-raw 13))
    (%gz-fill! hb head)
    ; the raise carries what the call decoded before the decision that
    ; failed: its whole windows are written, as busybox wrote them before
    ; it stopped
    (guard (e (if (eq? (cu-err-label e) (lit value))
                (do (let ((o (%lz-at (lit out) (e data)))) (if (null? o) () (out o)))
                    (if (eq? (%lz-at (lit lzma) (e data)) (lit short))
                      (%gz-end name "unexpected EOF")
                      (%gz-die name "corrupted data")))
                (error e)))
      (do (out (Unlzma feed z hb 0 13)) (go)))
    (%gz-write! fd (vec-ref hold 0) (vec-ref hold 1))))

; SRC's .Z stream decoded to FD, as unpack_Z_stream reads it, through
; busybox's buffer of 2048 bytes.  A bad magic, a header cut short, more
; than 16 bits and a code past the next entry are said and the output taken
; away; a first code that is not a byte, or a string too deep for the
; stack, is busybox's die, which ends the run and leaves the output.  None
; writes what the buffer holds.  Data cut short elsewhere is the end.
(def %z-unpack!
  (fn (_ name src fd)
    (import x/codec/uncompress)
    (def rd (%gz-reader src))
    (def hold (%lz-hold 2048))
    (def z (Uncompress stream))
    (def out (fn (_ r) (%lz-take! hold fd (first r) 0 (first (rest r)))))
    (def go
      (fn (self)
        (unless (Uncompress done? z)
          (let ((p (%gz-piece rd)))
            (if (null? p) (out (Uncompress finish z))
              (let ((at (vec-ref rd 2)))
                (do (vec-set! rd 2 (rest p))
                    (out (Uncompress feed z (first p) at (- (rest p) at)))
                    (cu-sweep-tick! 0)
                    (self))))))))
    (guard (e (if (eq? (cu-err-label e) (lit value))
                (let ((kind (%lz-at (lit compress) (e data))) (o (%lz-at (lit out) (e data))))
                  (do (if (null? o) () (out o))
                      (match
                        ((eq? kind (lit magic)) (%gz-die name "invalid magic"))
                        ((eq? kind (lit short)) (%gz-die name "short read"))
                        ((eq? kind (lit bits)) (%gz-die name (substring (e msg) 12 (byte-len (e msg)))))
                        ((eq? kind (lit undefined)) (%gz-die name "corrupted data"))
                        (#t (%gz-end name "corrupted data")))))
                (error e)))
      (go))
    (%gz-write! fd (vec-ref hold 0) (vec-ref hold 1))))

; SRC's lzop file decoded to FD, as lzop.c's do_lzo_decompress reads it:
; each block written once it is decoded, its checksums verified unless
; CHECKS is #f (-F).  Every error is busybox's die, which ends the run and
; leaves the output.
(def %lzo-unpack!
  (fn (_ name src fd checks)
    (import x/codec/unlzo)
    (def rd (%gz-reader src))
    (def z (Unlzo stream checks))
    (def out (fn (_ r) (%gz-write! fd (first r) (first (rest r)))))
    (def go
      (fn (self)
        (unless (Unlzo done? z)
          (let ((p (%gz-piece rd)))
            (if (null? p) (out (Unlzo finish z))
              (let ((at (vec-ref rd 2)))
                (do (vec-set! rd 2 (rest p))
                    (out (Unlzo feed z (first p) at (- (rest p) at)))
                    (cu-sweep-tick! 0)
                    (self))))))))
    (guard (e (if (eq? (cu-err-label e) (lit value))
                (let ((kind (%lz-at (lit lzo) (e data))) (o (%lz-at (lit out) (e data))))
                  (do (if (null? o) () (out o))
                      (%gz-end name
                        (match
                          ((eq? kind (lit format)) "bad magic number")
                          ((eq? kind (lit short)) "short read")
                          ((eq? kind (lit header))
                            (string-append "header_error " (cu-int->str (%lz-at (lit code) (e data)))))
                          ((eq? kind (lit split)) "this file is a split lzop file")
                          ((eq? kind (lit checksum)) "checksum error")
                          (#t "corrupted data")))))
                (error e)))
      (go))))

; busybox's xz reader starts as though a stream had just ended (its result's
; first value, X_OK, is XZ_STREAM_END's 1): zero bytes are passed over, and
; data is taken only from a 0xfd, the magic's first byte.  Anything else, or
; no data at all, ends it with nothing written and no error.
(def %xz-at-magic?
  (fn (self rd)
    (let ((p (%gz-piece rd)))
      (if (null? p) #f
        (let ((b (%gz-at-byte p (vec-ref rd 2))))
          (if (= b 0) (do (vec-set! rd 2 (+ (vec-ref rd 2) 1)) (self rd)) (= b 253)))))))

; SRC's streams decoded to FD, as unpack_xz_stream reads them: from the
; first 0xfd, every stream in turn, zero bytes between them, to the end or
; to a byte that cannot start one, which is not read.  Bad data, data cut
; short among it, is "corrupted data", what was decoded before it written.
(def %xz-unpack!
  (fn (_ name src fd)
    (import x/codec/unxz)
    (def rd (%gz-reader src))
    (def z (Unxz stream))
    (def out (fn (_ r) (%gz-write! fd (first r) (first (rest r)))))
    (def go
      (fn (self)
        (unless (Unxz done? z)
          (let ((p (%gz-piece rd)))
            (if (null? p) (out (Unxz finish z))
              (let ((at (vec-ref rd 2)))
                (do (vec-set! rd 2 (rest p))
                    (out (Unxz feed z (first p) at (- (rest p) at)))
                    (cu-sweep-tick! 0)
                    (self))))))))
    (when (%xz-at-magic? rd)
      (guard (e (if (eq? (cu-err-label e) (lit value))
                  (do (let ((o (%lz-at (lit out) (e data)))) (if (null? o) () (out o)))
                      (%gz-die name "corrupted data"))
                  (error e)))
        (go)))))

; --- the applets -------------------------------------------------------------------

; How a run goes, in a vector: the applet's name, unpacking?, -c, -f, -k, -t,
; zcat's check of the magic, the format (gz, bz2, lzma, compress, lzo or xz),
; bzip2's block size digit or whether lzop verifies checksums, and lzop's -v.
(def %gz-name (fn (_ t) (vec-ref t 0)))

(def %gz-run-guarded
  (fn (_ thunk)
    (guard (e (if (if (eq? (cu-err-label e) (lit gzip)) #t (eq? (cu-err-label e) (lit gzip-end)))
                (do (file-write 2 (string-append (e msg) "\n")) 1)
                (error e)))
      (thunk))))

(def cu-gzip
  (fn (_ argv stdin-thunk)
    (%gz-run-guarded
      (fn (_)
        (let ((o (cu-opts "gzip" (%gz-levels-gone argv))))
          (%gz-files (%gz-settings "gzip" o (lit gz)
                       (if (%gz-on? o "-d" "--decompress") #t
                         (if (%gz-on? o "--uncompress" "-t") #t
                           (Opts on? o "--test")))
                       #f #f 0)
            (Opts operands o) stdin-thunk))))))

(def cu-gunzip
  (fn (_ argv stdin-thunk)
    (%gz-run-guarded
      (fn (_)
        (let ((o (cu-opts "gunzip" argv)))
          (%gz-files (%gz-settings "gunzip" o (lit gz) #t #f #f 0) (Opts operands o) stdin-thunk))))))

(def cu-zcat
  (fn (_ argv stdin-thunk)
    (%gz-run-guarded
      (fn (_)
        (let ((o (cu-opts "zcat" argv)))
          (%gz-files (%gz-settings "zcat" o (lit gz) #t #t #t 0) (Opts operands o) stdin-thunk))))))

; busybox's bzip2 -d or -t is its bunzip2 read over the same words, which
; takes no -z, -s or level; the first of those it meets is refused, under
; bzip2's name
(def cu-bzip2
  (fn (_ argv stdin-thunk)
    (%gz-run-guarded
      (fn (_)
        (let ((o (cu-opts "bzip2" (%gz-levels-gone argv))))
          (if (%gz-on? o "-d" "-t")
            (let ((extra (%bz-only-letter argv)))
              (if (null? extra)
                (%gz-files (%gz-settings "bzip2" o (lit bz2) #t #f #f 0) (Opts operands o) stdin-thunk)
                (do (file-write 2 (%str-concat (list "bzip2: unrecognized option: " extra "\n")))
                    (cu-usage "bzip2"))))
            (%gz-files (%gz-settings "bzip2" o (lit bz2) #f #f #f (%bz-level argv))
              (Opts operands o) stdin-thunk)))))))

(def cu-bunzip2
  (fn (_ argv stdin-thunk)
    (%gz-run-guarded
      (fn (_)
        (let ((o (cu-opts "bunzip2" argv)))
          (%gz-files (%gz-settings "bunzip2" o (lit bz2) #t #f #f 0) (Opts operands o) stdin-thunk))))))

(def cu-bzcat
  (fn (_ argv stdin-thunk)
    (%gz-run-guarded
      (fn (_)
        (let ((o (cu-opts "bzcat" argv)))
          (%gz-files (%gz-settings "bzcat" o (lit bz2) #t #t #f 0) (Opts operands o) stdin-thunk))))))

; busybox's unlzma_main: bbunpack over the lzma stream; lzcat is unlzma -c
(def cu-unlzma
  (fn (_ argv stdin-thunk)
    (%gz-run-guarded
      (fn (_)
        (let ((o (cu-opts "unlzma" argv)))
          (%gz-files (%gz-settings "unlzma" o (lit lzma) #t #f #f 0) (Opts operands o) stdin-thunk))))))

(def cu-lzcat
  (fn (_ argv stdin-thunk)
    (%gz-run-guarded
      (fn (_)
        (let ((o (cu-opts "lzcat" argv)))
          (%gz-files (%gz-settings "lzcat" o (lit lzma) #t #t #f 0) (Opts operands o) stdin-thunk))))))

; lzma is unlzma that shows its usage unless given -d or -t
(def cu-lzma
  (fn (_ argv stdin-thunk)
    (%gz-run-guarded
      (fn (_)
        (let ((o (cu-opts "lzma" argv)))
          (if (if (Opts on? o "-d") #t (Opts on? o "-t"))
            (%gz-files (%gz-settings "lzma" o (lit lzma) #t #f #f 0) (Opts operands o) stdin-thunk)
            (cu-usage "lzma")))))))

; busybox's uncompress_main: bbunpack over the .Z stream, with only -c and -f
(def cu-uncompress
  (fn (_ argv stdin-thunk)
    (%gz-run-guarded
      (fn (_)
        (let ((o (cu-opts "uncompress" argv)))
          (%gz-files (%gz-settings "uncompress" o (lit compress) #t #f #f 0) (Opts operands o) stdin-thunk))))))

; busybox's lzop_main: bbunpack over lzop files, every letter of lzop's
; taken.  The input is kept unless -U, and -k keeps it whatever comes
; before.  Unpacking, -F reads without checking the checksums; packing, it
; writes none, and -C adds each compressed block's.
(def %lzo-run
  (fn (_ name argv stdin-thunk unpack cat)
    (%gz-run-guarded
      (fn (_)
        (let ((o (cu-opts name argv)))
          (let ((unpack (if unpack #t (Opts on? o "-d"))) (checks (not (Opts on? o "-F"))))
            (let ((t (%gz-settings name o (lit lzo) unpack cat #f
                       (if unpack checks (list (%lzo-level o) checks (if checks (Opts on? o "-C") #f))))))
              (do (vec-set! t 4 (if (Opts on? o "-k") #t (not (Opts on? o "-U"))))
                  (vec-set! t 9 (Opts on? o "-v"))
                  (%gz-files t (Opts operands o) stdin-thunk)))))))))

(def cu-lzop (fn (_ argv stdin-thunk) (%lzo-run "lzop" argv stdin-thunk #f #f)))

(def cu-unlzop (fn (_ argv stdin-thunk) (%lzo-run "unlzop" argv stdin-thunk #t #f)))

; lzop -dc
(def cu-lzopcat (fn (_ argv stdin-thunk) (%lzo-run "lzopcat" argv stdin-thunk #t #t)))

; busybox's unxz_main: bbunpack over the xz streams; xzcat is unxz -c
(def cu-unxz
  (fn (_ argv stdin-thunk)
    (%gz-run-guarded
      (fn (_)
        (let ((o (cu-opts "unxz" argv)))
          (%gz-files (%gz-settings "unxz" o (lit xz) #t #f #f 0) (Opts operands o) stdin-thunk))))))

(def cu-xzcat
  (fn (_ argv stdin-thunk)
    (%gz-run-guarded
      (fn (_)
        (let ((o (cu-opts "xzcat" argv)))
          (%gz-files (%gz-settings "xzcat" o (lit xz) #t #t #f 0) (Opts operands o) stdin-thunk))))))

; xz is unxz that shows its usage unless given -d or -t
(def cu-xz
  (fn (_ argv stdin-thunk)
    (%gz-run-guarded
      (fn (_)
        (let ((o (cu-opts "xz" argv)))
          (if (if (Opts on? o "-d") #t (Opts on? o "-t"))
            (%gz-files (%gz-settings "xz" o (lit xz) #t #f #f 0) (Opts operands o) stdin-thunk)
            (cu-usage "xz")))))))

(def %gz-on? (fn (_ o a b) (if (Opts on? o a) #t (Opts on? o b))))

; CAT writes to standard output whatever the options; ZCAT checks the magic;
; LEVEL is bzip2's block size digit, or for lzop whether checksums are
; verified.  lzop's -v is set after.
(def %gz-settings
  (fn (_ name o form unpack cat zcat level)
    (vec-build 10
      (fn (_ i)
        (match
          ((= i 0) name) ((= i 1) unpack)
          ((= i 2) (if cat #t (if (%gz-on? o "-c" "--stdout") #t (Opts on? o "--to-stdout"))))
          ((= i 3) (%gz-on? o "-f" "--force"))
          ((= i 4) (Opts on? o "-k"))
          ((= i 5) (%gz-on? o "-t" "--test"))
          ((= i 6) zcat)
          ((= i 7) form)
          ((= i 8) level)
          (#t #f))))))

; bbunpack: each name, or standard input; the status
(def %gz-files
  (fn (_ t names stdin-thunk)
    (def go
      (fn (self l status)
        (if (null? l) status
          (self (rest l) (if (= (%gz-one t (first l) stdin-thunk) 0) status 1)))))
    (go (if (null? names) (list "-") names) 0)))

; FILE.gz, FILE.bz2 or FILE.lzo for FILE, or FILE for FILE.gz and FILE.tar for
; FILE.tgz, or FILE for FILE.bz2, FILE.lzma, FILE.Z or FILE.xz; nil for
; another suffix.  lzop takes FILE for FILE.lzo and FILE.out for any other
; name.
(def %gz-new-name
  (fn (_ t file)
    (if (not (vec-ref t 1))
      (string-append file (match ((eq? (vec-ref t 7) (lit bz2)) ".bz2") ((eq? (vec-ref t 7) (lit lzo)) ".lzo") (#t ".gz")))
      (let ((n (byte-len file)))
        (match
          ((eq? (vec-ref t 7) (lit bz2))
            (if (gz-ends? file ".bz2") (substring file 0 (- n 4)) ()))
          ((eq? (vec-ref t 7) (lit lzma))
            (if (gz-ends? file ".lzma") (substring file 0 (- n 5)) ()))
          ((eq? (vec-ref t 7) (lit compress))
            (if (gz-ends? file ".Z") (substring file 0 (- n 2)) ()))
          ((eq? (vec-ref t 7) (lit lzo))
            (if (gz-ends? file ".lzo") (substring file 0 (- n 4)) (string-append file ".out")))
          ((eq? (vec-ref t 7) (lit xz))
            (if (gz-ends? file ".xz") (substring file 0 (- n 3)) ()))
          ((gz-ends? file ".gz") (substring file 0 (- n 3)))
          ((gz-ends? file ".tgz") (string-append (substring file 0 (- n 4)) ".tar"))
          (#t ()))))))

(def gz-ends?
  (fn (_ s e)
    (if (< (byte-len s) (byte-len e)) #f
      (string=? (substring s (- (byte-len s) (byte-len e)) (byte-len s)) e))))

; One name, as bbunpack takes it; 0, or 1 where it failed.
(def %gz-one
  (fn (_ t file stdin-thunk)
    (def name (%gz-name t))
    (def stdin? (string=? file "-"))
    (def st (if stdin? () (file-stat-full file)))
    (match
      ((if (not stdin?) (null? st) #f)
        (do (%gz-say name (%str-concat (list file ": " (%gz-why (lit stat) file)))) 1))
      (#t
        (let ((src (cu-pieces file stdin-thunk)))
          (if (Err err? src)
            (do (%gz-say name (%str-concat (list file ": " (file-err-text src)))) 1)
            (%gz-to t file stdin? st (%gz-checked t src))))))))

(def %gz-why
  (fn (_ op name) (file-err-text (Err from-errno (Err errno-of -1) op name))))

; zcat takes gzip's magic, bzip2's "BZ" or xz's six bytes, as busybox's
; setup_unzip_on_fd tells them, the run's format set to match, and refuses
; what begins with none of them; xz's first two bytes with fewer than four
; after them end the run, as its read of them dies.  The source, its first
; piece put back.
(def %gz-checked
  (fn (_ t src)
    (if (not (vec-ref t 6)) src
      (let ((p (src)))
        (if (Err err? p) (error p)
          (let ((form (%gz-form p)))
            (when (eq? form (lit short)) (%gz-end (%gz-name t) "short read"))
            (if (null? form) (%gz-die (%gz-name t) "no gzip/bzip2/xz magic")
              (let ((first? (list #t)))
                (do (vec-set! t 7 form)
                    (fn (_ . how)
                      (if (pair? how) (src (first how))
                        (if (first first?) (do (%set-first! first? #f) p) (src)))))))))))))

; the format piece P begins with: gz, bz2, xz, short for xz's first two
; bytes and fewer than four after them, or nil
(def %gz-form
  (fn (_ p)
    (if (< (rest p) 2) ()
      (let ((a (%gz-at-byte p 0)) (b (%gz-at-byte p 1)))
        (match
          ((if (= a 31) (= b 139) #f) (lit gz))
          ((if (= a 66) (= b 90) #f) (lit bz2))
          ((if (= a 253) (= b 55) #f)
            (match
              ((< (rest p) 6) (lit short))
              ((%gz-bytes-are? p 2 (list 122 88 90 0)) (lit xz))
              (#t ())))
          (#t ()))))))

(def %gz-at-byte (fn (_ p i) (& (char->integer (byte-at (first p) i)) 255)))

; do P's bytes from I hold BYTES?
(def %gz-bytes-are?
  (fn (self p i bytes)
    (if (null? bytes) #t
      (if (= (%gz-at-byte p i) (first bytes)) (self p (+ i 1) (rest bytes)) #f))))

; where the run's output goes, and what is removed after
(def %gz-to
  (fn (_ t file stdin? st src)
    (def name (%gz-name t))
    (def to-file (not (if stdin? #t (if (vec-ref t 2) #t (vec-ref t 5)))))
    (def new (if to-file (%gz-new-name t file) ()))
    (match
      ((if to-file (null? new) #f)
        (do (%gz-close-src src) (%gz-say name (string-append file ": unknown suffix - ignored")) 1))
      ((not to-file)
        (let ((fd (if (vec-ref t 5) (file-open-wronly "/dev/null") 1)))
          (let ((r (guard (e (do (%gz-close-src src) (if (vec-ref t 5) (file-close fd) ()) (error e)))
                     (%gz-work t src fd (list 0)))))
            (do (%gz-close-src src) (if (vec-ref t 5) (file-close fd) ()) r))))
      (#t (%gz-to-file t file st src new)))))

(def %gz-close-src (fn (_ src) (src (lit close))))

; bbunpack's -v line once FILE is replaced with NEW.  Its percent is 100 less
; the input's size times 100 over what the unpacker answered, all as an
; unsigned int; lzop's unpacker answers 1, not the bytes it wrote, so the
; line shows 100 less the size times 100, wrapped.
(def %lzo-uint 4294967296)
(def %lzo-replaced
  (fn (_ file st new)
    (let ((p (% (* (cu-stat-get st (lit size)) 100) %lzo-uint)))
      (file-write 2 (%str-concat (list file ": " (cu-int->str (% (- (+ 100 %lzo-uint) p) %lzo-uint))
                                       "% - replaced with " new "\n"))))))

(def %gz-to-file
  (fn (_ t file st src new)
    (def name (%gz-name t))
    (def mode (& (cu-stat-get st (lit mode)) 4095))
    (if (vec-ref t 3) (guard (e ()) (file-unlink new)) ())
    (let ((fd (File open new (list (lit wronly) (lit creat) (lit excl)) mode)))
      (if (< fd 0)
        (do (%gz-close-src src)
            (%gz-say name (%str-concat (list "can't open '" new "': " (file-err-text (file-open-err fd new)))))
            1)
        (let ((mtime (list 0)))
          ; an error gzip does not say itself still takes the new file away
          (let ((r (guard (e (do (%gz-close-src src)
                                 (file-close fd)
                                 (unless (eq? (cu-err-label e) (lit gzip-end)) (guard (_ ()) (file-unlink new)))
                                 (error e)))
                     (%gz-work t src fd mtime))))
            (do (%gz-close-src src)
                (file-close fd)
                (if (= r 0)
                  (do (if (= (first mtime) 0) () (guard (e ()) (file-set-times new (first mtime) (first mtime))))
                      (if (vec-ref t 9) (%lzo-replaced file st new) ())
                      (if (vec-ref t 4) () (guard (e ()) (file-unlink file))))
                  (guard (e ()) (file-unlink new)))
                r)))))))

; the data packed or unpacked to FD; 0, or 1 where it was bad (said)
(def %gz-work
  (fn (_ t src fd mtime)
    (guard (e (if (eq? (cu-err-label e) (lit gzip))
                (do (file-write 2 (string-append (e msg) "\n")) 1)
                (error e)))
      (do (match
            ((if (not (vec-ref t 1)) (eq? (vec-ref t 7) (lit bz2)) #f)
              (%bz-pack! src fd (vec-ref t 8)))
            ((if (not (vec-ref t 1)) (eq? (vec-ref t 7) (lit lzo)) #f)
              (%lzo-pack! (%gz-name t) src fd (vec-ref t 8)))
            ((not (vec-ref t 1)) (%gz-pack! src fd))
            ((eq? (vec-ref t 7) (lit bz2)) (%bz-unpack! (%gz-name t) src fd))
            ((eq? (vec-ref t 7) (lit lzma)) (%lz-unpack! (%gz-name t) src fd))
            ((eq? (vec-ref t 7) (lit compress)) (%z-unpack! (%gz-name t) src fd))
            ((eq? (vec-ref t 7) (lit lzo)) (%lzo-unpack! (%gz-name t) src fd (vec-ref t 8)))
            ((eq? (vec-ref t 7) (lit xz)) (%xz-unpack! (%gz-name t) src fd))
            (#t (%gz-unpack! (%gz-name t) src fd mtime)))
          0))))

; ARGV with gzip's levels taken out of the options before --: busybox reads
; and ignores -1 to -9, and a word that begins with a dash and a digit is
; otherwise an operand.  Its other letters stay, so -9c is -c.
(def %gz-levels-gone
  (fn (self argv)
    (match
      ((null? argv) ())
      ((string=? (first argv) "--") argv)
      ((%gz-level-word? (first argv))
        (let ((letters (filter (fn (_ c) (not (%gz-digit? c))) (rest (gz-word-bytes (first argv))))))
          (if (null? letters) (self (rest argv))
            (pair (bytes->str (pair 45 letters)) (self (rest argv))))))
      (#t (pair (first argv) (self (rest argv)))))))

(def %gz-digit? (fn (_ c) (if (>= c 49) (<= c 57) #f)))

(def %gz-level-word?
  (fn (_ w)
    (if (> (byte-len w) 1)
      (if (= (char->integer (byte-at w 0)) 45) (%gz-digit? (char->integer (byte-at w 1))) #f)
      #f)))

; a word of short options: a dash, then letters that do not start with one
(def %gz-short-word?
  (fn (_ w)
    (if (> (byte-len w) 1)
      (if (= (char->integer (byte-at w 0)) 45) (not (= (char->integer (byte-at w 1)) 45)) #f)
      #f)))

; bzip2's block size digit, as busybox reads its words before --: the lowest
; of the -1 to -9 given, -s counting as -2, 9 when none
(def %bz-level
  (fn (_ argv)
    (def word
      (fn (self bytes low)
        (if (null? bytes) low
          (self (rest bytes)
            (match
              ((%gz-digit? (first bytes)) (if (< (- (first bytes) 48) low) (- (first bytes) 48) low))
              ((= (first bytes) 115) (if (< 2 low) 2 low))
              (#t low))))))
    (def go
      (fn (self l low)
        (match
          ((null? l) low)
          ((string=? (first l) "--") low)
          ((%gz-short-word? (first l)) (self (rest l) (word (rest (gz-word-bytes (first l))) low)))
          (#t (self (rest l) low)))))
    (go argv 9)))

; the first letter in the short words before -- that bunzip2 does not take
; (-z, -s, -1 to -9), or nil
(def %bz-only-letter
  (fn (_ argv)
    (def word
      (fn (self bytes)
        (match
          ((null? bytes) ())
          ((%gz-digit? (first bytes)) (bytes->str (list (first bytes))))
          ((= (first bytes) 115) "s")
          ((= (first bytes) 122) "z")
          (#t (self (rest bytes))))))
    (def go
      (fn (self l)
        (match
          ((null? l) ())
          ((string=? (first l) "--") ())
          ((%gz-short-word? (first l))
            (let ((c (word (rest (gz-word-bytes (first l))))))
              (if (null? c) (self (rest l)) c)))
          (#t (self (rest l))))))
    (go argv)))

; --- tar's z ------------------------------------------------------------------------

; SRC's pieces inflated for tar, as busybox's child gunzip hands them over: an
; error is said, under tar's name, and the data ends there, for tar to say
; what it makes of that.
(def gz-tar-pieces
  (fn (_ src)
    (def pieces (%gz-inflate-pieces "tar" src (list 0)))
    (def over (list #f))
    (def none (str-make-raw 1))
    (fn (_ . how)
      (match
        ((pair? how) (src (first how)))
        ((first over) (pair none 0))
        (#t (guard (e (if (eq? (cu-err-label e) (lit gzip))
                        (do (file-write 2 (string-append (e msg) "\n"))
                            (%set-first! over #t)
                            (pair none 0))
                        (error e)))
              (pieces)))))))

; SRC with its first piece looked at: (GZIP? . SOURCE), the source handing
; that piece out again first
(def gz-sniff
  (fn (_ src)
    (let ((p (src)))
      (if (Err err? p) (pair #f (fn (_ . how) (if (pair? how) (src (first how)) p)))
        (let ((again (list #t)))
          (pair (if (>= (rest p) 2)
                  (if (= (char->integer (byte-at (first p) 0)) 31)
                    (= (char->integer (byte-at (first p) 1)) 139) #f) #f)
                (fn (_ . how)
                  (if (pair? how) (src (first how))
                    (if (first again) (do (%set-first! again #f) p) (src))))))))))

; --- an rpm's payload --------------------------------------------------------------

; (HEAD . SOURCE): SRC's first piece grown to N bytes, or all there are where
; fewer, and SRC handing it out first -- the magic is read from that piece alone
(def %gz-gathered
  (fn (_ src n)
    (def grow
      (fn (self p)
        (if (>= (rest p) n) p
          (let ((q (src)))
            (if (if (Err err? q) #t (= (rest q) 0)) p (self (cu-run-join p q 0 (rest q))))))))
    (let ((p (src)))
      (if (Err err? p) (error p)
        (let ((head (grow p)) (again (list #t)))
          (pair head
            (fn (_ . how)
              (if (pair? how) (src (first how))
                (if (first again) (do (%set-first! again #f) head) (src))))))))))

; the run's settings for a payload unpacked under NAME: as FORM, or as its
; magic tells it where FORM is nil
(def %gz-payload
  (fn (_ name form)
    (vec-build 10
      (fn (_ i)
        (match
          ((= i 0) name) ((= i 1) #t) ((= i 2) #t) ((= i 6) (null? form))
          ((= i 7) (if (null? form) (lit gz) form)) ((= i 8) 0)
          (#t #f))))))

; SRC's first piece, grown to its magic, checked as setup_unzip_on_fd checks
; it: fewer than its 2 bytes is cut short, and no magic it knows ends the run
(def %gz-payload-src
  (fn (_ t src)
    (let ((g (%gz-gathered src 6)))
      (do (when (if (vec-ref t 6) (< (rest (first g)) 2) #f) (%gz-end (vec-ref t 0) "short read"))
          (%gz-checked t (rest g))))))

; SRC's pieces, an rpm's payload, unpacked to FD as rpm2cpio's
; setup_unzip_on_fd unpacks them, said under NAME: as FORM, or as their magic
; tells them where FORM is nil.  The status.
(def gz-unpack-to
  (fn (_ name src fd form)
    (def t (%gz-payload name form))
    (%gz-run-guarded (fn (_) (%gz-work t (%gz-payload-src t src) fd (list 0))))))

; SRC's pieces, unpacked as pieces by a child into a pipe these are read
; from, its errors said under NAME.  With FORM nil they are unpacked as their
; magic tells them, the magic checked here, where an error ends the caller's
; run, as setup_unzip_on_fd checks it; with a FORM the child unpacks them as
; that and checks all, as fork_transformer's child does.  The child exits on
; any error, a write to a pipe the caller has closed included.  Closing the
; source waits for the child.
(def gz-unpacked-pieces
  (fn (_ name src form)
    (def t (%gz-payload name form))
    (def s (if (null? form) (%gz-payload-src t src) src))
    (def p (sys-pipe))
    (def pid (sys-fork))
    (if (= pid 0)
      (do (sys-close (first p))
          (sys-exit (guard (e 1) (%gz-run-guarded (fn (_) (%gz-work t s (rest p) (list 0)))))))
      (do (sys-close (rest p))
          (let ((c (cu-fd-chunks (first p) "-")))
            (fn (_ . how)
              (match
                ((null? how) (c))
                ((eq? (first how) (lit close)) (do (c (lit close)) (sys-wait pid)))
                (#t (c (first how))))))))))

(provide coreutils/gzip cu-bunzip2 cu-bzcat cu-bzip2 cu-gunzip cu-gzip cu-lzcat cu-lzma cu-lzop cu-lzopcat cu-uncompress cu-unlzma cu-unlzop cu-unxz cu-xz cu-xzcat cu-zcat gz-at gz-copy gz-ends? gz-sink
  gz-sink-close! gz-sink-write! gz-sniff gz-tar-pieces gz-unpack-to gz-unpacked-pieces)
