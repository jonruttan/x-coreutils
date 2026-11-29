; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/fsfreeze.x -- fsfreeze: writes to a file system halted, or let go
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; util-linux/fsfreeze.c: --freeze or --unfreeze, one of them and not both,
; by any prefix getopt_long takes, and one MOUNTPOINT; anything else is the
; usage.  MOUNTPOINT, opened O_RDONLY, is given FIFREEZE or FITHAW with no
; argument.

(module coreutils/fsfreeze)

(import coreutils/cli cu-opts cu-usage)
(import coreutils/fsioctl cu-fifreeze cu-fithaw cu-fs-ioctl)
(import coreutils/prims file-close file-err-text file-open-err file-write libc-strerror)

(def %fz-fail
  (fn (_ msg) (do (file-write 2 (%str-concat (list "fsfreeze: " msg "\n"))) 1)))

(def %fz-run
  (fn (_ freeze? mp)
    (def fd (File open mp (lit rdonly)))
    (if (< fd 0)
      (%fz-fail (%str-concat (list "can't open '" mp "': " (file-err-text (file-open-err fd mp)))))
      (let ((e (cu-fs-ioctl fd (if freeze? cu-fifreeze cu-fithaw) ())))
        (file-close fd)
        ; libbb's xioctl names the request by its argument's source text,
        ; here the whole expression fsfreeze_main passes
        (if (= e 0) 0
          (%fz-fail (%str-concat (list "(opts & 1) ? FIFREEZE : FITHAW: " (libc-strerror e)))))))))

(def cu-fsfreeze
  (fn (_ argv stdin-thunk)
    (let ((o (cu-opts "fsfreeze" argv)))
      (def ops (Opts operands o))
      (def freeze? (Opts on? o "--freeze"))
      (if (if (null? ops) #t (if (pair? (rest ops)) #t (eq? freeze? (Opts on? o "--unfreeze"))))
        (cu-usage "fsfreeze")
        (%fz-run freeze? (first ops))))))
