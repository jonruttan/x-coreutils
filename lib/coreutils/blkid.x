; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/blkid.x -- blkid: the label, UUID and type of each volume
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; util-linux/blkid.c: a line for each BLOCKDEV named, or each device under
; /dev, that volumeid.x knows.  Every word is a device's name, one starting
; with a dash too; a name that does not open, or holds nothing known, is passed
; over in silence and the status is 0 all the same.

(module coreutils/blkid)

(import coreutils/prims file-write map string=?)
(import coreutils/volumeid cu-volumes cu-volumes-of)

(def %bi-field
  (fn (_ name value)
    (if (if (null? value) #t (string=? value "")) ""
      (%str-concat (list " " name "=\"" value "\"")))))

; display_uuid_cache's line for the entry (PATH TYPE LABEL UUID)
(def %bi-line
  (fn (_ entry)
    (def path (first entry))
    (def type (first (rest entry)))
    (def label (first (rest (rest entry))))
    (def uuid (first (rest (rest (rest entry)))))
    (%str-concat
      (list path ":" (%bi-field "LABEL" label) (%bi-field "UUID" uuid) (%bi-field "TYPE" type) "\n"))))

(def cu-blkid
  (fn (_ argv stdin-thunk)
    (map (fn (_ entry) (file-write 1 (%bi-line entry)))
      (if (null? argv) (cu-volumes "blkid") (cu-volumes-of argv)))
    0))
