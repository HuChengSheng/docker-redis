IMAGE := huchengsheng/redis
VERSION := $(strip $(file <VERSION))
TAG := $(IMAGE):$(VERSION)

.PHONY: all build check test
all: build

build:
	docker build --tag $(TAG) .

check:
	bash scripts/check-release.sh

test: check build
	bash scripts/integration.sh $(TAG)
