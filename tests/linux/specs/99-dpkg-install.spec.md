# @weight 2
# @timeout-scale 6

busybox's dpkg -i, -u, --configure, -r and -P (archival/dpkg.c) against
busybox-extra's, as root, in the container's own root, where a package is
put.  `hello.deb` holds a program, a link to it, an absolute link (held
back and made last) and a configuration file, with the four scripts, each
writing a line to /tmp/dk-log; `hello2.deb` is its next version.  The
others hold a dependency, alternatives, a pre-dependency, a conflict, a
failing script, a hard link, no version, no control member, or a control
member through lzma.  A case clears what the packages touch, makes
/var/lib/dpkg with an info directory and one of the status files, or none,
runs PRE through the shell with busybox-extra as $BB, then the applet in
/tmp/dki-w; then each side's output, status, status file, info files, log and
every path the packages touch, compared: `same`, or the two answers when
they differ.

## the comparison

### the applet against busybox's, from the same clean state

```cu
(do (def dk-q (fn (_ w) (string-append "'" (Str8 replace "'" "'\\''" w) "'")))
    (def dk-sh (fn (_ cmd) (proc-run (list "/bin/sh" "-c" cmd))))
    (def dk-bb "/usr/local/bin/busybox-extra")
    ; spec files share one container in parallel, and busybox's dpkg names
    ; /var/lib/dpkg: this file's own mount namespace puts a tmpfs there
    (def dk-mnt (= (in-call (cu-ptr-call (cu-libc-sym "unshare") 131072)) 0))
    (when dk-mnt (in-call (cu-ptr-call (cu-libc-sym "mount") "none" "/" 0 278528 0)))
    (def dk-var (if dk-mnt (= (in-call (cu-ptr-call (cu-libc-sym "mount") "tmpfs" "/var/lib" "tmpfs" 0 0)) 0) #f))
    (file-write-all "/tmp/dki-fx.b64" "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AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==")
    (dk-sh "rm -rf /tmp/dki-fx && mkdir /tmp/dki-fx && cd /tmp/dki-fx && base64 -d < /tmp/dki-fx.b64 | tar xzf -")
    (def dk-paths "/usr/bin/hello /usr/bin/hi /usr/bin/abs /usr/share/hello /etc/hello.conf /etc/hello.conf.dpkg-new /usr/share/needs /usr/share/alt /usr/share/user /usr/share/early /usr/share/clash /usr/share/failpre /usr/share/failpost /usr/share/nover /usr/share/hard")
    (def dk-clear! (fn (_ st pre)
      (dk-sh (%str-concat (list "rm -rf /var/lib/dpkg /tmp/dk-log /tmp/dki-w " dk-paths
                                " && mkdir -p /var/lib/dpkg/info /tmp/dki-w && cp /tmp/dki-fx/fx/*.deb /tmp/dki-w/"
                                (if (string=? st "none") "" (string-append " && cp /tmp/dki-fx/fx/" st ".status /var/lib/dpkg/status"))
                                " && cd /tmp/dki-w && BB=" dk-bb " && { " pre "; } > /dev/null 2>&1")))))
    ; the state the run left: the status files, the info files, the log and
    ; every path the packages touch
    (def dk-state (fn (_)
      (do (dk-sh (%str-concat (list "{ for f in /var/lib/dpkg/status /var/lib/dpkg/status.udeb.bak; do echo \"== $f\"; cat \"$f\" 2>&1; done; "
                                    "echo '== info'; for f in $(ls /var/lib/dpkg/info 2>&1 | sort); do echo \"$f\"; cksum < \"/var/lib/dpkg/info/$f\" 2>&1; done; "
                                    "echo '== log'; cat /tmp/dk-log 2>&1; echo '== paths'; "
                                    "for p in $(find " dk-paths " 2>/dev/null | sort); do stat -c '%n %A %U %G %s %h' \"$p\"; "
                                    "if [ -L \"$p\" ]; then readlink \"$p\"; elif [ -f \"$p\" ]; then cksum < \"$p\"; fi; done; } > /tmp/dki-st 2>&1")))
          (file-read-all "/tmp/dki-st"))))
    (def dk-shown (fn (_)
      (do (dk-sh "sed '/^BusyBox v/{N;d;}' /tmp/dki-e > /tmp/dki-e2")
          (%str-concat (list (file-read-all "/tmp/dki-o") "stderr:\n" (file-read-all "/tmp/dki-e2"))))))
    (def dk-x (fn (_ st pre argv)
      (do (dk-clear! st pre)
          (def pid (sys-fork))
          (when (= pid 0)
            (let ((o (file-open-write "/tmp/dki-o")) (e (file-open-write "/tmp/dki-e")))
              (do (Sys chdir "/tmp/dki-w") (sys-dup2 o 1) (sys-dup2 e 2) (sys-exit (guard (e 99) (cu-run argv ""))))))
          (def code (sys-wait pid))
          (%str-concat (list (dk-shown) "status " (cu-int->str code) "\n" (dk-state))))))
    (def dk-b (fn (_ st pre argv)
      (do (dk-clear! st pre)
          (dk-sh (%str-concat (list "cd /tmp/dki-w && " dk-bb " " (Str8 join " " (map dk-q argv))
                                    " < /dev/null > /tmp/dki-o 2> /tmp/dki-e; echo $? > /tmp/dki-s")))
          (%str-concat (list (dk-shown) "status " (file-read-all "/tmp/dki-s") (dk-state))))))
    (def dk-case (fn (_ st pre argv)
      (do (def a (dk-x st pre argv))
          (def b (dk-b st pre argv))
          (display (if (string=? a b) "same\n" (%str-concat (list "ours:\n" a "busybox:\n" b)))))))
    (display (match ((not dk-var) "no namespace") ((file-exists? "/tmp/dki-fx/fx/hello.deb") "made") (#t "no fixtures")))
    ())
```
---
    made

## putting packages in

### -i through gzip, from an empty status file

```cu
(dk-case "empty" ":" (list "dpkg" "-i" "hello.deb"))
```
---
    same

### -i through xz

```cu
(dk-case "empty" ":" (list "dpkg" "-i" "hello.xz.deb"))
```
---
    same

### -i of a data member as it is

```cu
(dk-case "empty" ":" (list "dpkg" "--install" "hello.none.deb"))
```
---
    same

### -i among other packages

```cu
(dk-case "base" ":" (list "dpkg" "-i" "hello.deb"))
```
---
    same

### -u: unpacked, not set up

```cu
(dk-case "empty" ":" (list "dpkg" "-u" "hello.deb"))
```
---
    same

### --configure after -u

```cu
(dk-case "empty" "$BB dpkg -u hello.deb" (list "dpkg" "--configure" "hello"))
```
---
    same

### -C after -u

```cu
(dk-case "empty" "$BB dpkg -u hello.deb" (list "dpkg" "-C" "hello"))
```
---
    same

### -i over the version installed: the old removed, the configuration file new

```cu
(dk-case "empty" "$BB dpkg -i hello.deb" (list "dpkg" "-i" "hello2.deb"))
```
---
    same

### -i over it with -F confold

```cu
(dk-case "empty" "$BB dpkg -i hello.deb" (list "dpkg" "-F" "confold" "-i" "hello2.deb"))
```
---
    same

### -i over it with --force-confnew

```cu
(dk-case "empty" "$BB dpkg -i hello.deb" (list "dpkg" "--force-confnew" "-i" "hello2.deb"))
```
---
    same

### -i over it with the configuration file edited

```cu
(dk-case "empty" "$BB dpkg -i hello.deb; echo edited > /etc/hello.conf" (list "dpkg" "-i" "hello2.deb"))
```
---
    same

### -i of the same version again

```cu
(dk-case "empty" "$BB dpkg -i hello.deb" (list "dpkg" "-i" "hello.deb"))
```
---
    same

### a dependency missing

```cu
(dk-case "empty" ":" (list "dpkg" "-i" "needs.deb"))
```
---
    same

### a dependency missing, -F depends

```cu
(dk-case "empty" ":" (list "dpkg" "-F" "depends" "-i" "needs.deb"))
```
---
    same

### a dependency missing, --force-depends

```cu
(dk-case "empty" ":" (list "dpkg" "--force-depends" "-i" "needs.deb"))
```
---
    same

### alternatives none of which is there

```cu
(dk-case "empty" "$BB dpkg -i hello.deb" (list "dpkg" "-i" "alt.deb"))
```
---
    same

### a dependency met by a package put in with it, and one it provides

```cu
(dk-case "empty" ":" (list "dpkg" "-i" "user.deb" "hello.deb"))
```
---
    same

### a dependency by a name only provided, with nothing installed

```cu
(dk-case "empty" ":" (list "dpkg" "-i" "user.deb"))
```
---
    same

### a pre-dependency on a package only being put in

```cu
(dk-case "empty" ":" (list "dpkg" "-i" "early.deb" "hello.deb"))
```
---
    same

### a pre-dependency on a package installed

```cu
(dk-case "empty" "$BB dpkg -i hello.deb" (list "dpkg" "-i" "early.deb"))
```
---
    same

### a conflict with a package installed

```cu
(dk-case "empty" "$BB dpkg -i hello.deb" (list "dpkg" "-i" "clash.deb"))
```
---
    same

### a preinst that fails

```cu
(dk-case "empty" ":" (list "dpkg" "-i" "failpre.deb"))
```
---
    same

### a postinst that fails

```cu
(dk-case "empty" ":" (list "dpkg" "-i" "failpost.deb"))
```
---
    same

### a control file with no version

```cu
(dk-case "empty" ":" (list "dpkg" "-i" "nover.deb"))
```
---
    same

### a control file with no version, beside one with

```cu
(dk-case "empty" ":" (list "dpkg" "-i" "nover.deb" "hello.deb"))
```
---
    same

### a package with no control member

```cu
(dk-case "empty" ":" (list "dpkg" "-i" "nocontrol.deb"))
```
---
    same

### a control member through lzma, which dpkg does not take

```cu
(dk-case "empty" ":" (list "dpkg" "-i" "lzctl.deb"))
```
---
    same

### a hard link, its target named from where dpkg runs, not there

```cu
(dk-case "empty" ":" (list "dpkg" "-i" "hard.deb"))
```
---
    same

### a hard link to a file where dpkg runs

```cu
(dk-case "empty" "mkdir -p usr/share/hard && echo here > usr/share/hard/file" (list "dpkg" "-i" "hard.deb"))
```
---
    same

### a package that is not there

```cu
(dk-case "empty" ":" (list "dpkg" "-i" "nope.deb"))
```
---
    same

### a file that is not a package

```cu
(dk-case "empty" "echo hello > text.deb" (list "dpkg" "-i" "text.deb"))
```
---
    same

### no info directory

```cu
(dk-case "empty" "rmdir /var/lib/dpkg/info" (list "dpkg" "-i" "hello.deb"))
```
---
    same

### --configure of a package unknown

```cu
(dk-case "empty" ":" (list "dpkg" "--configure" "zzz"))
```
---
    same

### -i with no package

```cu
(dk-case "empty" ":" (list "dpkg" "-i"))
```
---
    same

### -i and -u: the usage

```cu
(dk-case "empty" ":" (list "dpkg" "-i" "-u" "hello.deb"))
```
---
    same

### -l after -i

```cu
(dk-case "empty" "$BB dpkg -i hello.deb user.deb" (list "dpkg" "-l"))
```
---
    same

### no status file

```cu
(dk-case "none" ":" (list "dpkg" "-i" "hello.deb"))
```
---
    same

## taking packages out

### -r: the files gone, the configuration file kept

```cu
(dk-case "empty" "$BB dpkg -i hello.deb" (list "dpkg" "-r" "hello"))
```
---
    same

### --remove with the configuration file edited

```cu
(dk-case "empty" "$BB dpkg -i hello.deb; echo edited > /etc/hello.conf" (list "dpkg" "--remove" "hello"))
```
---
    same

### -r with a file of another's in its directory

```cu
(dk-case "empty" "$BB dpkg -i hello.deb; echo mine > /usr/share/hello/mine" (list "dpkg" "-r" "hello"))
```
---
    same

### -r of a package unpacked, not set up

```cu
(dk-case "empty" "$BB dpkg -u hello.deb" (list "dpkg" "-r" "hello"))
```
---
    same

### -r of a package removed already

```cu
(dk-case "empty" "$BB dpkg -i hello.deb; $BB dpkg -r hello" (list "dpkg" "-r" "hello"))
```
---
    same

### -r of a package named twice

```cu
(dk-case "empty" "$BB dpkg -i hello.deb" (list "dpkg" "-r" "hello" "hello"))
```
---
    same

### -r of a package unknown

```cu
(dk-case "empty" ":" (list "dpkg" "-r" "zzz"))
```
---
    same

### -r of a package only provided

```cu
(dk-case "empty" "$BB dpkg -i hello.deb" (list "dpkg" "-r" "greeter"))
```
---
    same

### -r of a package another depends on

```cu
(dk-case "empty" "$BB dpkg -i hello.deb user.deb" (list "dpkg" "-r" "hello"))
```
---
    same

### -r of it with -F depends

```cu
(dk-case "empty" "$BB dpkg -i hello.deb user.deb" (list "dpkg" "-F" "depends" "-r" "hello"))
```
---
    same

### -r of both

```cu
(dk-case "empty" "$BB dpkg -i hello.deb user.deb" (list "dpkg" "-r" "hello" "user"))
```
---
    same

### -r with a prerm that fails

```cu
(dk-case "empty" "$BB dpkg -i hello.deb; echo exit 3 > /var/lib/dpkg/info/hello.prerm" (list "dpkg" "-r" "hello"))
```
---
    same

### -r among other packages

```cu
(dk-case "base" "$BB dpkg -i hello.deb" (list "dpkg" "-r" "hello"))
```
---
    same

### -r of a package with no list

```cu
(dk-case "base" ":" (list "dpkg" "-r" "base"))
```
---
    same

### -P: every file gone, the postrm run

```cu
(dk-case "empty" "$BB dpkg -i hello.deb" (list "dpkg" "-P" "hello"))
```
---
    same

### --purge of a package removed

```cu
(dk-case "empty" "$BB dpkg -i hello.deb; $BB dpkg -r hello" (list "dpkg" "--purge" "hello"))
```
---
    same

### -P of a package purged already

```cu
(dk-case "empty" "$BB dpkg -i hello.deb; $BB dpkg -P hello" (list "dpkg" "-P" "hello"))
```
---
    same

### -P with a postrm that fails

```cu
(dk-case "empty" "$BB dpkg -i hello.deb; echo exit 1 > /var/lib/dpkg/info/hello.postrm" (list "dpkg" "-P" "hello"))
```
---
    same

### -P of a package another depends on

```cu
(dk-case "empty" "$BB dpkg -i hello.deb user.deb" (list "dpkg" "-P" "hello"))
```
---
    same

### -P of a package with a section, among others

```cu
(dk-case "base" ":" (list "dpkg" "-P" "base"))
```
---
    same

### -r of a package not installed

```cu
(dk-case "base" ":" (list "dpkg" "-r" "gone"))
```
---
    same

### -i after -r, the configuration file there

```cu
(dk-case "empty" "$BB dpkg -i hello.deb; $BB dpkg -r hello" (list "dpkg" "-i" "hello2.deb"))
```
---
    same

### -i after -P

```cu
(dk-case "empty" "$BB dpkg -i hello.deb; $BB dpkg -P hello" (list "dpkg" "-i" "hello.deb"))
```
---
    same

### -l after -r

```cu
(dk-case "empty" "$BB dpkg -i hello.deb; $BB dpkg -r hello" (list "dpkg" "-l"))
```
---
    same

### -r with no package

```cu
(dk-case "empty" ":" (list "dpkg" "-r"))
```
---
    same

### -r and -P: the usage

```cu
(dk-case "empty" ":" (list "dpkg" "-r" "-P" "hello"))
```
---
    same

## the clean-up

```cu
(do (dk-sh (%str-concat (list "rm -rf /var/lib/dpkg /tmp/dk-log /tmp/dki-w /tmp/dki-fx /tmp/dki-fx.b64 /tmp/dki-o /tmp/dki-e /tmp/dki-e2 /tmp/dki-s /tmp/dki-st " dk-paths)))
    (display "gone")
    ())
```
---
    gone
