# Copyright (c) 2026 p4rol
#
# Permission to use, copy, modify, and distribute this software for any
# purpose with or without fee is hereby granted, provided that the above
# copyright notice and this permission notice appear in all copies.
#
# THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES
# WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF
# MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR
# ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES
# WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN
# ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF
# OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.
#
# netboot: works with BSD make and GNU make. There is nothing to compile.

PREFIX?=	/usr/local
SBINDIR?=	$(PREFIX)/sbin
MANDIR?=	$(PREFIX)/man
SHAREDIR?=	$(PREFIX)/share/netboot
EXAMPLEDIR?=	$(PREFIX)/share/examples/netboot
FISHDIR?=	$(PREFIX)/share/fish/vendor_completions.d

all:
	@echo "Nothing to compile: make test, then doas make install"

test:
	ksh -n netboot
	sh tests/test_licence.sh .
	ksh tests/test_netboot.sh "$$(pwd)"

# -Wwarning, not -Wstyle: the manual's STYLE notes (80 columns, the Ox and
# Fx macros) wait for 4.1.0, with tests/test_style.sh
lint-man:
	mandoc -Tlint -Wwarning netboot.8

# share/ goes to SHAREDIR whole. A file there that this release no longer
# has is removed, but a backup (*.bak) stays.
install:
	install -d $(DESTDIR)$(SBINDIR) $(DESTDIR)$(MANDIR)/man8 \
	    $(DESTDIR)$(FISHDIR) $(DESTDIR)$(EXAMPLEDIR) $(DESTDIR)$(SHAREDIR)
	install -m 555 netboot $(DESTDIR)$(SBINDIR)/netboot
	install -m 444 netboot.8 $(DESTDIR)$(MANDIR)/man8/netboot.8
	install -m 444 netboot.fish $(DESTDIR)$(FISHDIR)/netboot.fish
	install -m 444 examples/* $(DESTDIR)$(EXAMPLEDIR)/
	here=$$(pwd); cd share && \
	    find . -type d | while read -r d; do \
		install -d -m 755 "$(DESTDIR)$(SHAREDIR)/$$d" || exit 1; done && \
	    find . -type f | while read -r f; do \
		install -m 444 "$$f" "$(DESTDIR)$(SHAREDIR)/$$f" || exit 1; done && \
	    cd "$(DESTDIR)$(SHAREDIR)" && \
	    find . -type f ! -name '*.bak' | while read -r f; do \
		[ -f "$$here/share/$$f" ] || { echo "removed $(SHAREDIR)/$${f#./}"; rm -f "$$f"; }; done

.PHONY: all test lint-man install
