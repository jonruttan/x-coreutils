; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/findfs.x -- findfs: the device that holds a named volume
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; util-linux/findfs.c: LABEL=label or UUID=uuid, sought among the devices
; under /dev in the order they are walked, the first that matches printed.  A
; name under /dev/ is printed as it stands, a word of any other kind is the
; usage, and the words after the first are not read.  Nothing found is status
; 1 with nothing said.

(module coreutils/findfs)

(import coreutils/cli cu-usage)
(import coreutils/prims byte-len file-write string-append string=? substring)
(import coreutils/volumeid cu-volumes)

(def %ff-tail (fn (_ word n) (substring word n (byte-len word))))

; the first device whose label is LABEL; a volume with none is not matched
(def %ff-by-label
  (fn (_ label)
    (def got
      (List find
        (fn (_ entry)
          (let ((l (first (rest (rest entry)))))
            (if (string=? l "") #f (string=? l label))))
        (cu-volumes "findfs")))
    (if (null? got) () (first got))))

; the first device whose UUID is UUID, whatever the case; an empty one is that
; of the first volume without
(def %ff-by-uuid
  (fn (_ uuid)
    (def want (Str8 downcase uuid))
    (def got
      (List find
        (fn (_ entry) (string=? (Str8 downcase (first (rest (rest (rest entry))))) want))
        (cu-volumes "findfs")))
    (if (null? got) () (first got))))

(def %ff-say
  (fn (_ path)
    (if (null? path) 1 (do (file-write 1 (string-append path "\n")) 0))))

(def cu-findfs
  (fn (_ argv stdin-thunk)
    (def word (if (null? argv) "" (first argv)))
    (match
      ((Str8 starts? "/dev/" word) (%ff-say word))
      ((Str8 starts? "UUID=" word) (%ff-say (%ff-by-uuid (%ff-tail word 5))))
      ((Str8 starts? "LABEL=" word) (%ff-say (%ff-by-label (%ff-tail word 6))))
      (#t (cu-usage "findfs")))))
