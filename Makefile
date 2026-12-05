SHELL := /bin/sh

BIN_DIR := $(HOME)/.local/bin
CONFIG_DIR := $(HOME)/.config/wt

REPO := $(CURDIR)

.PHONY: test install uninstall

test:
	./test/run.sh

install:
	@set -eu; \
	mkdir -p "$(BIN_DIR)" "$(CONFIG_DIR)"; \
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
	link "$(REPO)/bin/wt" "$(BIN_DIR)/wt"; \
	link "$(REPO)/shell/wt.zsh" "$(CONFIG_DIR)/wt.zsh"; \
	link "$(REPO)/shell/wt.bash" "$(CONFIG_DIR)/wt.bash"; \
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
	unlink "$(REPO)/bin/wt" "$(BIN_DIR)/wt"; \
	unlink "$(REPO)/shell/wt.zsh" "$(CONFIG_DIR)/wt.zsh"; \
	unlink "$(REPO)/shell/wt.bash" "$(CONFIG_DIR)/wt.bash"; \
	echo "Uninstalled wt."
