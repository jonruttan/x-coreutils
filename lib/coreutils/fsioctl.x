; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/fsioctl.x -- the file system ioctls of <linux/fs.h>
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The requests fstrim and fsfreeze make, by their _IOWR encodings in
; <linux/fs.h>, and the one door they go through: the ioctl syscall, as
; ioctl is variadic.  Darwin has none of these; there each answers ENOTTY,
; the errno a file system without the call gives on Linux, rather than a
; Linux request number reaching a Darwin file system.

(module coreutils/fsioctl)

(import coreutils/inetd in-call)

; _IOWR('X', 119, int), _IOWR('X', 120, int), _IOWR('X', 121, struct fstrim_range)
(def cu-fifreeze 0xC0045877)
(def cu-fithaw 0xC0045878)
(def cu-fitrim 0xC0185879)

; ENOTTY, 25 on Darwin and Linux alike (x/type/err.x)
(def %fi-enotty 25)

; REQUEST on FD over ARG (a buffer, or nil for none): 0, or the errno it
; failed with
(def cu-fs-ioctl
  (fn (_ fd request arg)
    (if os-darwin? %fi-enotty
      (let ((r (in-call ((syscall-door (lit ioctl)) fd request arg))))
        (if (< r 0) (Err errno-of r) 0)))))
