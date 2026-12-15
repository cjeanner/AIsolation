USERNAME := $(shell id -un)
USER_UID := $(shell id -u)
USER_GID := $(shell id -g)
DATE     := $(shell date +%s)

CURRENT_DIR := $(patsubst %/,%,$(dir $(abspath $(firstword $(MAKEFILE_LIST)))))
CONTEXT     := $(CURRENT_DIR)

PUBLIC_FILE  := $(CURRENT_DIR)/Containerfile
PUBLIC_IMAGE ?= localhost/agent-sandbox:public

INSTALL_BROWSER ?= true
INSTALL_MEDIA   ?= true
CACHE_BUST      ?= $(DATE)

.DEFAULT_GOAL := build
.PHONY: all build public

all: build

build: public

public:
	@echo "🏗️  Building public image $(PUBLIC_IMAGE) for $(USERNAME) (UID: $(USER_UID), GID: $(USER_GID))..."
	podman build \
		--pull=newer \
		--build-arg USERNAME=$(USERNAME) \
		--build-arg UID=$(USER_UID) \
		--build-arg GID=$(USER_GID) \
		--build-arg INSTALL_BROWSER=$(INSTALL_BROWSER) \
		--build-arg INSTALL_MEDIA=$(INSTALL_MEDIA) \
		--build-arg CACHE_BUST=$(CACHE_BUST) \
		-t $(PUBLIC_IMAGE) \
		-f $(PUBLIC_FILE) \
		$(CONTEXT)
