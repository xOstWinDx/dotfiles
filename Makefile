.PHONY: install deploy doctor update check help

help:
	@printf '%s\n' \
	  'dotfiles — modern Linux workstation bootstrap' \
	  '' \
	  'Usage:' \
	  '  make install   Run the interactive installer' \
	  '  make deploy    Deploy configs and shell integration' \
	  '  make doctor    Check the installation' \
	  '  make update    Pull the repo and re-apply the saved profile' \
	  '  make check     Syntax-check scripts and configs (uses shellcheck if present)'

install:
	bash install.sh

deploy:
	bash bin/dotfiles deploy

doctor:
	bash bin/dotfiles doctor

update:
	bash bin/dotfiles update

check:
	@set -e; \
	for f in install.sh bin/dotfiles lib/*.sh configs/bash/*.bash; do \
	  bash -n "$$f"; \
	done; \
	if command -v shellcheck >/dev/null 2>&1; then \
	  shellcheck -x -f gcc install.sh bin/dotfiles lib/*.sh; \
	else \
	  echo "shellcheck not installed; syntax check passed"; \
	fi
	@if command -v jq >/dev/null 2>&1; then \
	  for f in configs/micro/settings.json configs/fastfetch/config.jsonc; do \
	    jq empty "$$f" >/dev/null; \
	  done; \
	  echo "JSON configs valid"; \
	fi
