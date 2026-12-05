SHELL := /bin/sh

BINDIR ?= $(HOME)/.local/bin
CONFIGDIR ?= $(HOME)/.config/wt

REPO := $(CURDIR)

.PHONY: test install uninstall

test:
	./test/run.sh

install:
	@set -eu; \
	mkdir -p "$(BINDIR)" "$(CONFIGDIR)"; \
	link() { \
	  src=$$1; dest=$$2; \
	  if [ -L "$$dest" ]; then \
	    if [ "$$(readlink "$$dest")" = "$$src" ]; then return 0; fi; \
	    echo "wt: refusing to replace symlink $$dest" >&2; return 1; \
	  fi; \
	  if [ -e "$$dest" ]; then \
	    echo "wt: refusing to replace existing file $$dest" >&2; return 1; \
	  fi; \
	  ln -s "$$src" "$$dest"; \
	}; \
	link "$(REPO)/bin/wt" "$(BINDIR)/wt"; \
	link "$(REPO)/shell/wt.zsh" "$(CONFIGDIR)/wt.zsh"; \
	link "$(REPO)/shell/wt.bash" "$(CONFIGDIR)/wt.bash"; \
	printf '%s\n' "" "Installed wt." "" \
	  "Add to ~/.zshrc:" \
	  '  path+=("$$HOME/.local/bin")' \
	  '  source "$$HOME/.config/wt/wt.zsh"' \
	  "" \
	  "For bash, add instead:" \
	  '  export PATH="$$HOME/.local/bin:$$PATH"' \
	  '  source "$$HOME/.config/wt/wt.bash"' \
	  ""

uninstall:
	@set -eu; \
	unlink() { \
	  src=$$1; dest=$$2; \
	  if [ -L "$$dest" ] && [ "$$(readlink "$$dest")" = "$$src" ]; then \
	    rm -f "$$dest"; \
	  fi; \
	}; \
	unlink "$(REPO)/bin/wt" "$(BINDIR)/wt"; \
	unlink "$(REPO)/shell/wt.zsh" "$(CONFIGDIR)/wt.zsh"; \
	unlink "$(REPO)/shell/wt.bash" "$(CONFIGDIR)/wt.bash"; \
	echo "Uninstalled wt."
