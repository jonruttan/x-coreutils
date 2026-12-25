; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/readdir.x -- a directory's entries as readdir gives them
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; libbb/iterate_on_dir.c hands its callback every entry readdir answers, .
; and .. among them, in the order the file system keeps them; File
; list-dir drops the two.  This reads the getdents64 batches itself
; (getdirentries64 on Darwin) through x/platform/dirent's decoder, the
; one File list-dir uses, and keeps every name in the order read.

(module coreutils/readdir)

(import x/platform/dirent dirent-names)
(import coreutils/prims byte-at byte-len file-close reverse str-make-raw string-append)

(def %rd-dirents (syscall-door (if os-darwin? (lit getdirentries64) (lit getdents64))))

; DIR's entry names in readdir's order, . and .. kept; nil when DIR cannot
; be opened, as iterate_on_dir then walks nothing
(def cu-readdir
  (fn (_ dir)
    (def fd (File open dir (list (lit rdonly) (lit directory))))
    (if (< fd 0) ()
      (let ((buf (str-make-raw 4096)) (basep (str-make-raw 8)))
        (def names
          (let go ((acc ()))
            (let ((n (%rd-dirents fd buf 4096 basep)))
              (if (> n 0) (go (dirent-names buf n acc)) acc))))
        (file-close fd)
        (reverse names)))))

; the file type in what a stat answered, or the errno it failed with
(def %rd-type
  (fn (_ st)
    (if (number? st) st
      (let go ((es st))
        (match
          ((null? es) ())
          ((eq? (first (first es)) (lit file-type)) (rest (first es)))
          (#t (go (rest es))))))))

; PATH's file type by lstat, 'file 'dir 'link and the rest as File lstat
; names them, or the errno it failed with, for the C library's own text
; of it, as perror gives
(def cu-lstat-type
  (fn (_ path)
    (%rd-type (guard (e (Assoc get (lit errno) (e data))) (File lstat path)))))

; the same by stat, a link followed
(def cu-stat-type
  (fn (_ path)
    (%rd-type (guard (e (Assoc get (lit errno) (e data))) (File stat path)))))

; concat_path_file: DIR and NAME with one / between them
(def cu-concat-path
  (fn (_ dir name)
    (def k (byte-len dir))
    (if (if (> k 0) (= (byte-at dir (- k 1)) #\/) #f)
      (string-append dir name)
      (%str-concat (list dir "/" name)))))
