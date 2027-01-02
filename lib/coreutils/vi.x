; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/vi.x -- vi, the editor
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; busybox's vi is the editor-vi library's, editor/vi/editor; the applet is that
; vi on the terminal, its :version this bundle's.  What other applets share
; with it -- a window's size, the keys a terminal sends -- is the library's too.

(module coreutils/vi)

(import editor/vi/editor Vi vi-dim vi-key-down vi-key-end vi-key-home
  vi-key-page-down vi-key-page-up vi-key-up vi-sequences vi-version-at)

; the version make install stamped this bundle with, or dev
(def cu-bundle-version (fn (_) (vi-version-at (Bundle root "coreutils"))))

(def %cu-vi (Vi make))
((%cu-vi commands) command! "version" 1 (fn (_) (Vi message! (cu-bundle-version))))

(def cu-vi (fn (_ argv . stdin) (%cu-vi run argv)))

(provide coreutils/vi cu-bundle-version cu-vi vi-dim vi-key-down vi-key-end
  vi-key-home vi-key-page-down vi-key-page-up vi-key-up vi-sequences)
