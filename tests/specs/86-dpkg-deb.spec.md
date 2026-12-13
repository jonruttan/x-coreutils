# @weight 1

busybox's dpkg-deb (archival/dpkg_deb.c).  Every expectation is busybox
1.36.1's own output, built from its defconfig and run in alpine with TZ=UTC,
less the banner line its usage text starts with.  A `|` marks the end of each
line written to standard output, and `after:` what a command run in the
directory after shows: each path, its mode, a link's target, and a file's
links and cksum.  Owners and times are not shown: the run here is not root,
and dpkg-deb restores no time.

## the fixtures

### dpkg-deb 1.23's packages of one small tree, and a run of an applet in a fresh directory

`hi.xz.deb`, `hi.gz.deb`, `hi.none.deb` and `hi.zst.deb` are one package,
built by dpkg-deb -Z; `hi.bz2.deb` and `hi.lzma.deb` are its members
compressed again and put back by binutils' ar, the lzma one with a gzip
control.  It holds a configuration file, a program, a hard link and a
symlink to it, a documentation file, and a file owned by nobody in a private
directory.  `mislabel.deb`'s data.tar.gz holds xz; `longname.deb` names
control.tar.lzma, 16 bytes, in a long-name table; `cut.deb` is the first 300
bytes of `hi.gz.deb` and `text.deb` is text.  `ls.sh` lists a tree.  Each run
is in `/tmp/x-cu-deb/w`, made afresh from them, with PRE run there first and
standard input the file IN (`-` for none) on descriptor 0.

```cu
(do (proc-run (list "/bin/sh" "-c" "rm -rf /tmp/x-cu-deb && mkdir -p /tmp/x-cu-deb")) (Sys setenv "TZ" "UTC") (def db-f (fn (_ n) (string-append "/tmp/x-cu-deb/" n))) (file-write-all (db-f "fx.b64") "H4sIACXMHmsAA+2dC1xM6f/Hz1S6TC67CSWt031Ccz3TiKSbJEVSyCXNrZqaZjIzXbeaEraL2KXIsooibCgqbEvJ9ccmuaZSlEvYVCopav4zRWx2xf7NWK+e9wtnzDnPeZ55Ps/3+3yf5zznHK8QHCRt8Hg8hUyGe7amvVs8EendvgYmkEnigxBTPILAeAIBISEQTJZ6ycQE8gVUnrgovlzOB48TH+bl9YH9r39H3/YrwSsE58PC0sKIWAaTJqU8xPVhiiD/qD/B1FSsP0ImIhQKHhHXHZ5AIuKJEIyXUnn+wiDXX8ecyqP7WKDF6rOoHBMai0PlheJgGA+/Bf/OvxIhJSB9ez3RRCweTedyBDwuGyuuTElrwg2UnkSi9KW3XuxjRrByN5zv7vx49nEIiheevvQjZOmDEiUz5G2ihY01nnLiohYp41FmLjsmMFxbXCMzSudfR1qvle2+Mm2kDXzLcb3vGnlLSPxHjIPv/Dbi2Pm+7Mw9ilHyc52s0q7aFZUfKuXKTd8zhG5I3auQgjqavVl155Ao19FZ36G+wSoM/Ubx4ngnblk4L2PCiB9jBPuz/SMuRoRlh80JZJyodN7d9rD8j7s0aKozBnWuMfEKdDZtc/idm+bWiXOCfa2M+GYpE0mKOpPtba3liqwWYS5HLlFLz/Q6Psk/wsaZzrl/4s8pWsiwwiV299c1CNSP5j083H5heKCH06szqvUWLsR49acWmkrdhXBbyZLG68taqrKzRsapNiDq+fW5vyhUQHN+pCzTkqe0tlovUETNeri4dm2swiJvS9/snZhDQeZ8xbLsQku8MOGY7jaMPSbQoDoKzaAKqH1SwB+hJgH5GzVOVzWPhVDLhKsv/oiSqLHSMCbiW+H9VBiSi1LGx1qiDqhj9DdsUVyTKKl15DIy9E2r8nzzYa9+2V7EcS1rLAM6P3QLUrbRaN2jidcpRzjYw2V/FPsZlA21gjbfs92SYq/tqGKUPup/j3i8B7863b6INVmYKaexc6nJ0lnxtF1tS+Zb3hiOT5u0wfzwD/vupgQNiUloX788ONF8wvXDxecSHaf6fX/kxMtLESbjXmxmIbR9FQ7pmhk1k59buW6YM3FI7Ia6U3srZqmvOl+3tUYD8l0l1/mD2chVjl4cx9Qg+ftbtnrdNCVdQLOc9n9PPFFx1c39oKn7IfQmdD51lUeF70/bF6l6zMi/PdkvK8fx8M1wx8fDkMXtP7HSfI8/Lbvd8WdNw6n8zGX2v+jcEYyONG+xrd88P/Vu6IbGuJtL3HP+6Gw4cz/Lwr199W8r1X8N2RHhEqbj5tvtscM1eZ7xAjVnFWPPOw5J8y4e02/cEBzQeG6lQciTWeQdxZULfJrnxGu7azVQLEW90tI4IYmf3f7F/l/ADBFI0fsP6P8lPUB//y9OAPy/LOBwBTAVDqDS/ajeTPSXLg1A1vTGf95h0nQAA8Z/JKS//ROIpsD+ZcHfxn/iOIBA6Rua/SViIPRq+cH4zzts4PQkAr4v/fgE5Z6yyMk33LCafQqvoXhne8tE3erK0/mq6t8OORhv1Oj+fP+wGwz9LUeF3Btb5R/uPXP3peULB5crpzZTcrPib8U55jW4Hr46ZdrF3cdZSWolyMEkNrp6tGr5uQz5hzOaLH75vvFIm6rbgrMFDTfWqXs3iPaxIp8Wsgvbl19I3qOKvSy65ZbkSC5/FoJehBKVJInUX01u6RJiRS5xV1/d7HCw7B7TtLNk69O9dTHMg+o72w7UHVL/UyflpCGRNf7Zvu9mPs/YPzvUuf7F4eUvS6JrfttbfTUzsibRdXH7jpkFx+jr1Z2yCxD/zNDxsRsCp9XNG1/bvMS+evn/RJfOVf2c8qBEdEtUuHj7g8JkdMfy4ja3vPwD8fJ6pJBIc2WzJ7lWlqh35cKWjnkgaAiAMBDUF+NJqvtjFCMS/q7Gb831K8aPO9u8LWKUZsGRjtSrw2NCq5iNab75ChnR+cPD259MCdi6s3YRbVfpQ5ecaR27Hh3MwcziZXnnfbfueFdd05aJJkl5jsNqllwcteNnRjarYN+OJIQQlHlganC33ahdTzbdP9/J3712hii8KwKzKSfSqbwGE/i7UHhY9LR0/71VxNa5T/evOKDaVhkzgiS3cX7S1nzNms6Dq892ph4U6V67n9LJp5ZN5wvHH7ixPLare42fuYh/tFCr9kjkg00WLo6ojeHdwtsiGvKkMNdF7QJ/0pxFopepR9vc6jY4QcKQbq3odtGfXQsJJXMu3+9anVsuKnAQjr9AaD1SL8zrxrWcy3zYMb19+nGRUXuqyE7zD5HZC8tK30paU+qfr0QeiStE66ldpeVC7dF6laKrcl0tz+cSOrrqheVd916m0upTjwtF8wVYJ1Fp2trK7R0WT1NiOnAvRYWBS09ff/4i8OGlmj06ZnaFKqXCApMFRzzOCZ4U5m3+XaRloDLqUVBETrf8++ZYVNIJbXhmwoCcIUgmvbHY/7O5HG8O1Z8ptS5gIP9PIb8X/1EIIP6TCW/8Pw4HfxKEyW/9/7u+nx3mT8X9v2cT/jJ9AA+cnkQ060u/DIKiINFroDGqv4+LQCUXaTtYhI4q/sMw3UPTUDNJ1/0Zerbn/GHWWe1mueF2p9qoxPMaq8LmaH0zLkuBv32Vg2sZ//os+/s7Ozd3mnXrN9dW8JInE429ZkVpy0/e4uxnNAX/6Effa6iaiw93ZqtnTC/fanDO91Ypw7pKXyRseimKq25NXvhySK3ZMxQtbuFs6440+5+dF+nleoTeJuVtyxoTxYvduOwo77e7p8YEXy0sW+rgf75S2BSeZHRVjrktyLl64roJ6cFBqmevZv6vZnNWwlpb9U2zulp/uzx7RnNK6k/ld5LWIlPD1+F/jiqLwNpFJcRdG++vHRImCF3QtO9bpYXGo71SQpJeaqlH2Q7PrZhUe2hnTLB7XlzNiMNZCWqMJU1a1bSZcqny1Irg3Qedi68NVatzW/0q0r3isbrXelLxc31uB7GTlWn4dhahR9SPUBFP/swqXDNIVtFjKKkbeQ97Zdo8FVulp2Sxd6wPzAt1HQJVzrwcty5s9sgi+gq7WLWkeuSmkv9ut6dV6a62capbuY0HThk0X09OyX+W8HjJM+PY6sc3Qm53dgbJ3atcX2SUHnN+k6tmMrqk+Nc5mNl3ITrFf+NCaOnGUJvdM9QuZoQkbqhfetHBLZzhNOxFbc695QmaVhO6R6+KLqI1LivpPmhEq9PVUl46yW9P4mFtR2wcVc4wvL0LFp2YtMap5aj2MRN9bQP9S/nHlNVuaDo3yrEOmjvPsxlxFkmL4yjK57r4CjOIdpX4+GOH7qPqrLjFdfdCF5YY2qIckng5WMjRpPYo/lZGU/r9DWemquhVd85baMcj1TQ9Uz206ZmcIq+jjTPaoFPXPuykrophIT44WKE1a0bRlRzVkJGiPxcbqNon82Mi4W21gqJvONonHtQYjrIVip6kHIj9mx5F7P/pgdId/g84/kfI/eN/IgVPAP5fFoD4/+Pj/y8slVToHf+HfMnxPxFPeH/8j+CB/csCadh/yMfY/+S3Vxy6KGGLFkOQwoMbuXYKRSfkopx1UKNfl8+RcHvCHSMRynQZCOU+OZR7ND1BUody2ywfb5t7VwlCVYjrFoKE8PWEnNPeLyUX1SAF98V9cV7IR84kmOL/Qbt4+ag0VJ94ha5Y/p25ItTKf68dCAA/QwBY3e6lJ9GDUfu79eOtrTcg1G6JTtC9NfFe77YDmTsfwBdH3P/7s/hsKo3J/nLzP3hi//7flEIC/b8skMb6D+8w3MAzNl9h/P+fnf/Hva3fDyg2UK89rjeLZlWPm6DXHiy9du/4TzLBJ70R4ED+3/T98R+CUID/lwXA/3/1/h/Mzn/Nbv6Ds/PSp9f/c7gc6V3+HcD/UxAS/r313whCBv5fFkhh/q/3uAHSE8QtAP86PVb6t6D0yEIhk9/EHP23PZ/faYPi7yk9axBkdw8KDEM8LlfwoeMG2v+VgsWJW4+XF4vN5EstD3yvE/pn/Qnkv+pPIJjiZToHMXj1xzEFdEkvJGkFYAny4KPH/iW9hxTzGMj+xf1Vf/snEWQagwxe+3fuvftgCuzDQi9g8vgsLmcKTBAHFVbi0IQlYNIFgTzxXiqbjXaisjgC8V8mbwo8h0vjMkJhc07P1pIZQvUPYDOxLE4Qlc1iWKBtmXw6jxUg6DkdFfbmMZkCFscbDfOpoXxJXl/6dwN6weICuHyxNHwpNu4B4z8Sob/9kwkynYMavPavp4MTjztwfB80k+7DhSUNQWzrTAYwUAAAAAAAAAAAAAAAAAAAAAAAAAAAAADg6+PNSuY3KwoHWjtIxCOTwdrB1wzya8fYnsVj0s3jk/Un4BFTCtBfFmDfXTwopTwGXjuK9F87QiHJ9Pk1g1f/N6u6poH1XIMSLC6Qz/vv+X8ykQz8vyzo1V+yfEx6eXy6/gQiBegvE97q78OSVh4D6k8kvnfvCFg7Lhv6rR0FUcAg4137J0opj0/3/yQKiQTBBFk4p0Fu/71VzPeh8phSiwD+Rf9vSgTjf5nwrv4MrnRmgj5dfyKJAub/ZEJ//X1Yn78J/Av9KUB/2fA3+rvMsLJ1mvEZ85AI/OH5P1L//t8Uken7awav/j4scDvnYAaLC6L+F+f/8MD/y4Re/dks2n9s/o9MBPrLgrf6SyPy66VH//d1/+D4T/L8eqC/9PmL/uKqEDA/fx698Z9EV4oY07fbPkzfi/9kfv239ykY/3zcQPu/UnokB6HfoOWdKVYmm82VSh49/p9C+ZTxvylCgmCi9GZ93zLI/T8AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAwGDDKwTH5mP5PtLMA//B93+LdxLI/d7/TURk++7dwfv+bz2YGcTkhcIBVIEPHMhhMHmwPmEKzBLwYQ7VnwlTOQzYn8tgwhgqzA/1Z7M4fkb8SXCwD4vuA/tT6XPnwwKqH5MPe/G4/rDAh4nWgwP9qXy/STCVD7NhLocdaiz+DPemFB/M82YKJvWclwpL3vks/lKyj9/zFd2PH+iP9mKJP+rqE3ThcNjRZrmVo+M0G5jP5QnE/xfnzGbCPCaVAZvw4ICpMIOLVvGfpo9h82ETtiRZgCQZPVAAm9AJJgS8MVqF5QUvgU0ce/ctmyopJgfueV6M+BtxIU0sYH2M5JSSgvQcZayLVmGye9N5/UM6fX+4f67UYD/Y6PsAHosjgPWJEUbG4iN6fhJs/s5p+cx3T6I7VVwNaAaX80VuYxDbvw8LG8YXYBlMmpTyGMD+CWRTfD/7J5GICLB/WaBjTuXRfSzQYvVZVI4JjcWhir3BwM/gRd48rBf2RBOxePTrNzhLHuMraU0DP8N3sllfekwerkth0S5lyLoUO9559mP5GLZcQbpt08OFDYtpOSe0w9QySuNxmdG+Qxun2z1qL59bP3aZX53hyu2WECphFElv+g7RWlVB1SN29l47VFfBLutbuKX5t5TWWDafG5eWGpmg+PzykABLLQfH0wpODBvvEb/opLSnGJpo1nTeJrM8n2cb4juTjntWsa6gz15OWUljjCnE1EzC59cNz+PmhsEJngu2qdGCg5+3MKNzdrQQLti4HUodumtmbd6VA8kKrrX04OTFBQVKU1A6sKX8FtipouvWd7YnHmtoWbatrpKfUpGgQhbE7ElTXxl9rDZlCmyzIkrVFCka/QLjqRIkV996ck/V+RDLyrPxhpnzogmtQ4xXDymxoq+xmzh5XMHaueHK5XajBOg3T0juqdqPUIdkRulXu0OGQtbrJmhHGQVCr/jbMvIjbU8YR89OVH34U1WG4wTF27BNGnHps9yWwtlqeY70mT9hjp4iT38qEv26t2HCbuW8X8pOqrWo7STreOqeLN50JNUGA2vAGr9TfxVlTzQvmIczOWpQ2pF+4YyJ7ShVOYW0QK/8yy0c+g+hTVEa00LwdqPZKhpjExymxWyqaqmsbFAq0VFc0rg/wZa5tr7qootHfFOUw/PuI92U9GpXt1UebuTEb132pO22tzOYpeQcg8HYX1VUuxMAyw1dqRGbFqOsIbfmTmyUjqcyvNIgVidqz9rHJVsy1xE1slHOm5eHYqadc8CM2HfcWn5d9FYhX97DfqOFZ2PIyRXY893LofFdOk+hTHbctxdu6BavqO4IRoJu31LaY1J1kqSkfGkWTjjWVln+Cou/CvUq6+ZWzQkB2klIQVAr5L9iLtSsmJaeg9ojOuQxDL/ZvwS141htdDrbwUKRveCY/urR2aaJzzCOqmvl2WeUJuQeOGVw5umun0caD08YP4O2N7NZpUHPaw64Uw0AAPxn+D9JRY3RALoAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==") (proc-run (list "/bin/sh" "-c" "cd /tmp/x-cu-deb && base64 -d < fx.b64 | tar xzf -")) (def db-home (Sys getcwd)) (def db-sh (fn (_ cmd) (proc-run (list "/bin/sh" "-c" (%str-concat (list "cd /tmp/x-cu-deb/w && { " cmd "; } < /dev/null > /dev/null 2>&1")))))) (def db-case (fn (_ in pre argv) (do (proc-run (list "/bin/sh" "-c" "cd /tmp/x-cu-deb && rm -rf w && mkdir w && cp -p fx/* w/")) (db-sh pre) (Sys chdir "/tmp/x-cu-deb/w") (sys-dup2 0 7) (sys-dup2 1 9) (sys-dup2 2 8) (def st (let ((ii (file-open-read (if (string=? in "-") "/dev/null" in))) (oo (file-open-write (db-f "o"))) (ee (file-open-write (db-f "e")))) (do (sys-dup2 ii 0) (sys-dup2 oo 1) (sys-dup2 ee 2) (def rs (cu-run argv "")) (sys-dup2 7 0) (sys-dup2 9 1) (sys-dup2 8 2) (file-close ii) (file-close oo) (file-close ee) rs))) (Sys chdir db-home) (display (%str-concat (list (Str8 replace "\n" "|\n" (file-read-all (db-f "o"))) "stderr:\n" (file-read-all (db-f "e")) "status " (cu-int->str st) "\n")))))) (def db-after (fn (_ cmd) (do (proc-run (list "/bin/sh" "-c" (%str-concat (list "cd /tmp/x-cu-deb/w && { " cmd "; } < /dev/null > /tmp/x-cu-deb/p 2>&1")))) (display (string-append "after:\n" (file-read-all (db-f "p"))))))) (display "made"))
```
---
    made

## the usage

### no file

```cu
(db-case "-" ":" (list "dpkg-deb" "-c"))
```
---
```output
stderr:
Usage: dpkg-deb [-cefxX] FILE [DIR]

Perform actions on Debian packages (.deb)

	-c	List files
	-f	Print control fields
	-e	Extract control files to DIR (default: ./DEBIAN)
	-x	Extract files to DIR (no default)
	-X	Verbose extract
status 1
```

### two letters

```cu
(db-case "-" ":" (list "dpkg-deb" "-cx" "hi.gz.deb" "d"))
```
---
```output
stderr:
Usage: dpkg-deb [-cefxX] FILE [DIR]

Perform actions on Debian packages (.deb)

	-c	List files
	-f	Print control fields
	-e	Extract control files to DIR (default: ./DEBIAN)
	-x	Extract files to DIR (no default)
	-X	Verbose extract
status 1
```

### three words

```cu
(db-case "-" ":" (list "dpkg-deb" "-x" "hi.gz.deb" "d" "e"))
```
---
```output
stderr:
Usage: dpkg-deb [-cefxX] FILE [DIR]

Perform actions on Debian packages (.deb)

	-c	List files
	-f	Print control fields
	-e	Extract control files to DIR (default: ./DEBIAN)
	-x	Extract files to DIR (no default)
	-X	Verbose extract
status 1
```

### -c with a directory

```cu
(db-case "-" ":" (list "dpkg-deb" "-c" "hi.gz.deb" "d"))
```
---
```output
stderr:
Usage: dpkg-deb [-cefxX] FILE [DIR]

Perform actions on Debian packages (.deb)

	-c	List files
	-f	Print control fields
	-e	Extract control files to DIR (default: ./DEBIAN)
	-x	Extract files to DIR (no default)
	-X	Verbose extract
status 1
```

### -f with a directory

```cu
(db-case "-" ":" (list "dpkg-deb" "-f" "hi.gz.deb" "d"))
```
---
```output
stderr:
Usage: dpkg-deb [-cefxX] FILE [DIR]

Perform actions on Debian packages (.deb)

	-c	List files
	-f	Print control fields
	-e	Extract control files to DIR (default: ./DEBIAN)
	-x	Extract files to DIR (no default)
	-X	Verbose extract
status 1
```

### -x without one

```cu
(db-case "-" ":" (list "dpkg-deb" "-x" "hi.gz.deb"))
```
---
```output
stderr:
Usage: dpkg-deb [-cefxX] FILE [DIR]

Perform actions on Debian packages (.deb)

	-c	List files
	-f	Print control fields
	-e	Extract control files to DIR (default: ./DEBIAN)
	-x	Extract files to DIR (no default)
	-X	Verbose extract
status 1
```

### -X without one

```cu
(db-case "-" ":" (list "dpkg-deb" "-X" "hi.gz.deb"))
```
---
```output
stderr:
Usage: dpkg-deb [-cefxX] FILE [DIR]

Perform actions on Debian packages (.deb)

	-c	List files
	-f	Print control fields
	-e	Extract control files to DIR (default: ./DEBIAN)
	-x	Extract files to DIR (no default)
	-X	Verbose extract
status 1
```

## -c: the data's files

### through xz

```cu
(db-case "-" ":" (list "dpkg-deb" "-c" "hi.xz.deb"))
```
---
```output
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./etc/|
-rw-r--r-- root/root        12 2023-11-14 22:13:20 ./etc/hi.conf|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/bin/|
-rwxr-xr-x root/root        18 2023-11-14 22:13:20 ./usr/bin/hi|
-rwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/bin/hi2 -> ./usr/bin/hi|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/doc/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/doc/hi/|
-rw-r--r-- root/root        11 2023-11-14 22:13:20 ./usr/share/doc/hi/README|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./var/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./var/lib/|
drwx------ root/root         0 2023-11-14 22:13:20 ./var/lib/hi/|
-rw-r----- nobody/nobody         6 2023-11-14 22:13:20 ./var/lib/hi/state|
lrwxrwxrwx root/root         0 2023-11-14 22:13:20 ./usr/bin/hello -> hi|
stderr:
status 0
```

### through gzip

```cu
(db-case "-" ":" (list "dpkg-deb" "-c" "hi.gz.deb"))
```
---
```output
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./etc/|
-rw-r--r-- root/root        12 2023-11-14 22:13:20 ./etc/hi.conf|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/bin/|
-rwxr-xr-x root/root        18 2023-11-14 22:13:20 ./usr/bin/hi|
-rwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/bin/hi2 -> ./usr/bin/hi|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/doc/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/doc/hi/|
-rw-r--r-- root/root        11 2023-11-14 22:13:20 ./usr/share/doc/hi/README|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./var/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./var/lib/|
drwx------ root/root         0 2023-11-14 22:13:20 ./var/lib/hi/|
-rw-r----- nobody/nobody         6 2023-11-14 22:13:20 ./var/lib/hi/state|
lrwxrwxrwx root/root         0 2023-11-14 22:13:20 ./usr/bin/hello -> hi|
stderr:
status 0
```

### through bzip2

```cu
(db-case "-" ":" (list "dpkg-deb" "-c" "hi.bz2.deb"))
```
---
```output
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./etc/|
-rw-r--r-- root/root        12 2023-11-14 22:13:20 ./etc/hi.conf|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/bin/|
-rwxr-xr-x root/root        18 2023-11-14 22:13:20 ./usr/bin/hi|
-rwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/bin/hi2 -> ./usr/bin/hi|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/doc/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/doc/hi/|
-rw-r--r-- root/root        11 2023-11-14 22:13:20 ./usr/share/doc/hi/README|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./var/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./var/lib/|
drwx------ root/root         0 2023-11-14 22:13:20 ./var/lib/hi/|
-rw-r----- nobody/nobody         6 2023-11-14 22:13:20 ./var/lib/hi/state|
lrwxrwxrwx root/root         0 2023-11-14 22:13:20 ./usr/bin/hello -> hi|
stderr:
status 0
```

### through lzma

```cu
(db-case "-" ":" (list "dpkg-deb" "-c" "hi.lzma.deb"))
```
---
```output
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./etc/|
-rw-r--r-- root/root        12 2023-11-14 22:13:20 ./etc/hi.conf|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/bin/|
-rwxr-xr-x root/root        18 2023-11-14 22:13:20 ./usr/bin/hi|
-rwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/bin/hi2 -> ./usr/bin/hi|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/doc/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/doc/hi/|
-rw-r--r-- root/root        11 2023-11-14 22:13:20 ./usr/share/doc/hi/README|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./var/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./var/lib/|
drwx------ root/root         0 2023-11-14 22:13:20 ./var/lib/hi/|
-rw-r----- nobody/nobody         6 2023-11-14 22:13:20 ./var/lib/hi/state|
lrwxrwxrwx root/root         0 2023-11-14 22:13:20 ./usr/bin/hello -> hi|
stderr:
status 0
```

### as it is

```cu
(db-case "-" ":" (list "dpkg-deb" "-c" "hi.none.deb"))
```
---
```output
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./etc/|
-rw-r--r-- root/root        12 2023-11-14 22:13:20 ./etc/hi.conf|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/bin/|
-rwxr-xr-x root/root        18 2023-11-14 22:13:20 ./usr/bin/hi|
-rwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/bin/hi2 -> ./usr/bin/hi|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/doc/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/doc/hi/|
-rw-r--r-- root/root        11 2023-11-14 22:13:20 ./usr/share/doc/hi/README|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./var/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./var/lib/|
drwx------ root/root         0 2023-11-14 22:13:20 ./var/lib/hi/|
-rw-r----- nobody/nobody         6 2023-11-14 22:13:20 ./var/lib/hi/state|
lrwxrwxrwx root/root         0 2023-11-14 22:13:20 ./usr/bin/hello -> hi|
stderr:
status 0
```

### through zstd, a member not read

```cu
(db-case "-" ":" (list "dpkg-deb" "-c" "hi.zst.deb"))
```
---
```output
stderr:
status 0
```

### the letter after the file

```cu
(db-case "-" ":" (list "dpkg-deb" "hi.gz.deb" "-c"))
```
---
```output
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./etc/|
-rw-r--r-- root/root        12 2023-11-14 22:13:20 ./etc/hi.conf|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/bin/|
-rwxr-xr-x root/root        18 2023-11-14 22:13:20 ./usr/bin/hi|
-rwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/bin/hi2 -> ./usr/bin/hi|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/doc/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/doc/hi/|
-rw-r--r-- root/root        11 2023-11-14 22:13:20 ./usr/share/doc/hi/README|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./var/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./var/lib/|
drwx------ root/root         0 2023-11-14 22:13:20 ./var/lib/hi/|
-rw-r----- nobody/nobody         6 2023-11-14 22:13:20 ./var/lib/hi/state|
lrwxrwxrwx root/root         0 2023-11-14 22:13:20 ./usr/bin/hello -> hi|
stderr:
status 0
```

### standard input, through gzip

```cu
(db-case "hi.gz.deb" ":" (list "dpkg-deb" "-c" "-"))
```
---
```output
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./etc/|
-rw-r--r-- root/root        12 2023-11-14 22:13:20 ./etc/hi.conf|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/bin/|
-rwxr-xr-x root/root        18 2023-11-14 22:13:20 ./usr/bin/hi|
-rwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/bin/hi2 -> ./usr/bin/hi|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/doc/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/doc/hi/|
-rw-r--r-- root/root        11 2023-11-14 22:13:20 ./usr/share/doc/hi/README|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./var/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./var/lib/|
drwx------ root/root         0 2023-11-14 22:13:20 ./var/lib/hi/|
-rw-r----- nobody/nobody         6 2023-11-14 22:13:20 ./var/lib/hi/state|
lrwxrwxrwx root/root         0 2023-11-14 22:13:20 ./usr/bin/hello -> hi|
stderr:
status 0
```

### standard input, as it is

```cu
(db-case "hi.none.deb" ":" (list "dpkg-deb" "-c" "-"))
```
---
```output
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./etc/|
-rw-r--r-- root/root        12 2023-11-14 22:13:20 ./etc/hi.conf|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/bin/|
-rwxr-xr-x root/root        18 2023-11-14 22:13:20 ./usr/bin/hi|
-rwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/bin/hi2 -> ./usr/bin/hi|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/doc/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./usr/share/doc/hi/|
-rw-r--r-- root/root        11 2023-11-14 22:13:20 ./usr/share/doc/hi/README|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./var/|
drwxr-xr-x root/root         0 2023-11-14 22:13:20 ./var/lib/|
drwx------ root/root         0 2023-11-14 22:13:20 ./var/lib/hi/|
-rw-r----- nobody/nobody         6 2023-11-14 22:13:20 ./var/lib/hi/state|
lrwxrwxrwx root/root         0 2023-11-14 22:13:20 ./usr/bin/hello -> hi|
stderr:
status 0
```

## -f: the control file

### through xz

```cu
(db-case "-" ":" (list "dpkg-deb" "-f" "hi.xz.deb"))
```
---
```output
Package: hi|
Version: 1.0|
Architecture: all|
Maintainer: Nobody <nobody@example.invalid>|
Description: a greeting|
 says hi|
stderr:
status 0
```

### through gzip

```cu
(db-case "-" ":" (list "dpkg-deb" "-f" "hi.gz.deb"))
```
---
```output
Package: hi|
Version: 1.0|
Architecture: all|
Maintainer: Nobody <nobody@example.invalid>|
Description: a greeting|
 says hi|
stderr:
status 0
```

### through bzip2

```cu
(db-case "-" ":" (list "dpkg-deb" "-f" "hi.bz2.deb"))
```
---
```output
Package: hi|
Version: 1.0|
Architecture: all|
Maintainer: Nobody <nobody@example.invalid>|
Description: a greeting|
 says hi|
stderr:
status 0
```

### as it is

```cu
(db-case "-" ":" (list "dpkg-deb" "-f" "hi.none.deb"))
```
---
```output
Package: hi|
Version: 1.0|
Architecture: all|
Maintainer: Nobody <nobody@example.invalid>|
Description: a greeting|
 says hi|
stderr:
status 0
```

## -e: the control files made

### in ./DEBIAN

```cu
(do (db-case "-" ":" (list "dpkg-deb" "-e" "hi.xz.deb")) (db-after "sh ls.sh DEBIAN"))
```
---
```output
stderr:
status 0
after:
DEBIAN drwxr-xr-x
DEBIAN/conffiles -rw-r--r-- 1 2244698115 13
DEBIAN/control -rw-r--r-- 1 940082341 120
DEBIAN/postinst -rwxr-xr-x 1 2456212988 25
```

### in DIR

```cu
(do (db-case "-" ":" (list "dpkg-deb" "-e" "hi.gz.deb" "ctl")) (db-after "sh ls.sh ctl"))
```
---
```output
stderr:
status 0
after:
ctl drwxr-xr-x
ctl/conffiles -rw-r--r-- 1 2244698115 13
ctl/control -rw-r--r-- 1 940082341 120
ctl/postinst -rwxr-xr-x 1 2456212988 25
```

### in a DIR there already

```cu
(do (db-case "-" "mkdir ctl && echo old > ctl/keep" (list "dpkg-deb" "-e" "hi.none.deb" "ctl")) (db-after "sh ls.sh ctl"))
```
---
```output
stderr:
status 0
after:
ctl drwxr-xr-x
ctl/conffiles -rw-r--r-- 1 2244698115 13
ctl/control -rw-r--r-- 1 940082341 120
ctl/keep -rw-r--r-- 1 2371713802 4
ctl/postinst -rwxr-xr-x 1 2456212988 25
```

### a control file there already

```cu
(do (db-case "-" "mkdir DEBIAN && echo old > DEBIAN/control" (list "dpkg-deb" "-e" "hi.gz.deb")) (db-after "sh ls.sh DEBIAN"))
```
---
```output
stderr:
dpkg-deb: can't open './control': File exists
status 1
after:
DEBIAN drwxr-xr-x
DEBIAN/conffiles -rw-r--r-- 1 2244698115 13
DEBIAN/control -rw-r--r-- 1 2371713802 4
```

## -x and -X: the data's files made

### -x through xz

```cu
(do (db-case "-" ":" (list "dpkg-deb" "-x" "hi.xz.deb" "d")) (db-after "sh ls.sh d"))
```
---
```output
stderr:
status 0
after:
d drwxr-xr-x
d/etc drwxr-xr-x
d/etc/hi.conf -rw-r--r-- 1 3157326141 12
d/usr drwxr-xr-x
d/usr/bin drwxr-xr-x
d/usr/bin/hello l -> hi
d/usr/bin/hi -rwxr-xr-x 2 3783648674 18
d/usr/bin/hi2 -rwxr-xr-x 2 3783648674 18
d/usr/share drwxr-xr-x
d/usr/share/doc drwxr-xr-x
d/usr/share/doc/hi drwxr-xr-x
d/usr/share/doc/hi/README -rw-r--r-- 1 3086469896 11
d/var drwxr-xr-x
d/var/lib drwxr-xr-x
d/var/lib/hi drwx------
d/var/lib/hi/state -rw-r----- 1 1912550224 6
```

### -x through gzip

```cu
(do (db-case "-" ":" (list "dpkg-deb" "-x" "hi.gz.deb" "d")) (db-after "sh ls.sh d"))
```
---
```output
stderr:
status 0
after:
d drwxr-xr-x
d/etc drwxr-xr-x
d/etc/hi.conf -rw-r--r-- 1 3157326141 12
d/usr drwxr-xr-x
d/usr/bin drwxr-xr-x
d/usr/bin/hello l -> hi
d/usr/bin/hi -rwxr-xr-x 2 3783648674 18
d/usr/bin/hi2 -rwxr-xr-x 2 3783648674 18
d/usr/share drwxr-xr-x
d/usr/share/doc drwxr-xr-x
d/usr/share/doc/hi drwxr-xr-x
d/usr/share/doc/hi/README -rw-r--r-- 1 3086469896 11
d/var drwxr-xr-x
d/var/lib drwxr-xr-x
d/var/lib/hi drwx------
d/var/lib/hi/state -rw-r----- 1 1912550224 6
```

### -x through bzip2

```cu
(do (db-case "-" ":" (list "dpkg-deb" "-x" "hi.bz2.deb" "d")) (db-after "sh ls.sh d"))
```
---
```output
stderr:
status 0
after:
d drwxr-xr-x
d/etc drwxr-xr-x
d/etc/hi.conf -rw-r--r-- 1 3157326141 12
d/usr drwxr-xr-x
d/usr/bin drwxr-xr-x
d/usr/bin/hello l -> hi
d/usr/bin/hi -rwxr-xr-x 2 3783648674 18
d/usr/bin/hi2 -rwxr-xr-x 2 3783648674 18
d/usr/share drwxr-xr-x
d/usr/share/doc drwxr-xr-x
d/usr/share/doc/hi drwxr-xr-x
d/usr/share/doc/hi/README -rw-r--r-- 1 3086469896 11
d/var drwxr-xr-x
d/var/lib drwxr-xr-x
d/var/lib/hi drwx------
d/var/lib/hi/state -rw-r----- 1 1912550224 6
```

### -x through lzma

```cu
(do (db-case "-" ":" (list "dpkg-deb" "-x" "hi.lzma.deb" "d")) (db-after "sh ls.sh d"))
```
---
```output
stderr:
status 0
after:
d drwxr-xr-x
d/etc drwxr-xr-x
d/etc/hi.conf -rw-r--r-- 1 3157326141 12
d/usr drwxr-xr-x
d/usr/bin drwxr-xr-x
d/usr/bin/hello l -> hi
d/usr/bin/hi -rwxr-xr-x 2 3783648674 18
d/usr/bin/hi2 -rwxr-xr-x 2 3783648674 18
d/usr/share drwxr-xr-x
d/usr/share/doc drwxr-xr-x
d/usr/share/doc/hi drwxr-xr-x
d/usr/share/doc/hi/README -rw-r--r-- 1 3086469896 11
d/var drwxr-xr-x
d/var/lib drwxr-xr-x
d/var/lib/hi drwx------
d/var/lib/hi/state -rw-r----- 1 1912550224 6
```

### -x as it is

```cu
(do (db-case "-" ":" (list "dpkg-deb" "-x" "hi.none.deb" "d")) (db-after "sh ls.sh d"))
```
---
```output
stderr:
status 0
after:
d drwxr-xr-x
d/etc drwxr-xr-x
d/etc/hi.conf -rw-r--r-- 1 3157326141 12
d/usr drwxr-xr-x
d/usr/bin drwxr-xr-x
d/usr/bin/hello l -> hi
d/usr/bin/hi -rwxr-xr-x 2 3783648674 18
d/usr/bin/hi2 -rwxr-xr-x 2 3783648674 18
d/usr/share drwxr-xr-x
d/usr/share/doc drwxr-xr-x
d/usr/share/doc/hi drwxr-xr-x
d/usr/share/doc/hi/README -rw-r--r-- 1 3086469896 11
d/var drwxr-xr-x
d/var/lib drwxr-xr-x
d/var/lib/hi drwx------
d/var/lib/hi/state -rw-r----- 1 1912550224 6
```

### -X names each

```cu
(do (db-case "-" ":" (list "dpkg-deb" "-X" "hi.gz.deb" "d")) (db-after "sh ls.sh d"))
```
---
```output
./|
./etc/|
./etc/hi.conf|
./usr/|
./usr/bin/|
./usr/bin/hi|
./usr/bin/hi2|
./usr/share/|
./usr/share/doc/|
./usr/share/doc/hi/|
./usr/share/doc/hi/README|
./var/|
./var/lib/|
./var/lib/hi/|
./var/lib/hi/state|
./usr/bin/hello|
stderr:
status 0
after:
d drwxr-xr-x
d/etc drwxr-xr-x
d/etc/hi.conf -rw-r--r-- 1 3157326141 12
d/usr drwxr-xr-x
d/usr/bin drwxr-xr-x
d/usr/bin/hello l -> hi
d/usr/bin/hi -rwxr-xr-x 2 3783648674 18
d/usr/bin/hi2 -rwxr-xr-x 2 3783648674 18
d/usr/share drwxr-xr-x
d/usr/share/doc drwxr-xr-x
d/usr/share/doc/hi drwxr-xr-x
d/usr/share/doc/hi/README -rw-r--r-- 1 3086469896 11
d/var drwxr-xr-x
d/var/lib drwxr-xr-x
d/var/lib/hi drwx------
d/var/lib/hi/state -rw-r----- 1 1912550224 6
```

### a file there already

```cu
(do (db-case "-" "mkdir -p d/etc && echo old > d/etc/hi.conf" (list "dpkg-deb" "-X" "hi.gz.deb" "d")) (db-after "sh ls.sh d"))
```
---
```output
./|
./etc/|
./etc/hi.conf|
stderr:
dpkg-deb: can't open './etc/hi.conf': File exists
status 1
after:
d drwxr-xr-x
d/etc drwxr-xr-x
d/etc/hi.conf -rw-r--r-- 1 2371713802 4
```

### DIR a file

```cu
(db-case "-" "echo > d" (list "dpkg-deb" "-x" "hi.gz.deb" "d"))
```
---
```output
stderr:
dpkg-deb: can't change directory to 'd': Not a directory
status 1
```

### DIR under one not there

```cu
(db-case "-" ":" (list "dpkg-deb" "-x" "hi.gz.deb" "a/b"))
```
---
```output
stderr:
dpkg-deb: can't change directory to 'a/b': No such file or directory
status 1
```

## no letter

### nothing shown

```cu
(db-case "-" ":" (list "dpkg-deb" "hi.gz.deb"))
```
---
```output
stderr:
status 0
```

### DIR made and gone into

```cu
(do (db-case "-" ":" (list "dpkg-deb" "hi.gz.deb" "d")) (db-after "sh ls.sh d"))
```
---
```output
stderr:
status 0
after:
d drwxr-xr-x
```

## what is not a package

### not there

```cu
(db-case "-" ":" (list "dpkg-deb" "-c" "nothere.deb"))
```
---
```output
stderr:
dpkg-deb: can't open 'nothere.deb': No such file or directory
status 1
```

### text

```cu
(db-case "-" ":" (list "dpkg-deb" "-c" "text.deb"))
```
---
```output
stderr:
dpkg-deb: invalid ar magic
status 1
```

### empty

```cu
(db-case "-" ": > empty.deb" (list "dpkg-deb" "-c" "empty.deb"))
```
---
```output
stderr:
dpkg-deb: short read
status 1
```

### cut short

```cu
(db-case "-" ":" (list "dpkg-deb" "-c" "cut.deb"))
```
---
```output
stderr:
status 0
```

### cut short, its control read

```cu
(db-case "-" ":" (list "dpkg-deb" "-f" "cut.deb"))
```
---
```output
stderr:
dpkg-deb: unexpected end of file
dpkg-deb: short read
status 0
```

### a directory

```cu
(db-case "-" ":" (list "dpkg-deb" "-c" "."))
```
---
```output
stderr:
dpkg-deb: short read
status 1
```

### data.tar.gz that holds xz

```cu
(db-case "-" ":" (list "dpkg-deb" "-c" "mislabel.deb"))
```
---
```output
stderr:
dpkg-deb: invalid magic
dpkg-deb: short read
status 0
```

### its control read

```cu
(db-case "-" ":" (list "dpkg-deb" "-f" "mislabel.deb"))
```
---
```output
Package: hi|
Version: 1.0|
Architecture: all|
Maintainer: Nobody <nobody@example.invalid>|
Description: a greeting|
 says hi|
stderr:
status 0
```

### a long member name

```cu
(db-case "-" ":" (list "dpkg-deb" "-c" "longname.deb"))
```
---
```output
stderr:
dpkg-deb: long filenames not supported
status 1
```
