IMAGE := huchengsheng/redis
VERSION := $(strip $(file <VERSION))
TAG := $(IMAGE):$(VERSION)

.PHONY: all build check test test-modules
all: build

build:
	docker build --tag $(TAG) .

check:
	bash scripts/check-release.sh

test: check build
	bash scripts/integration.sh $(TAG)

ifeq ($(firstword $(subst ., ,$(VERSION))),7)
test-modules: check
	docker build --target stack --tag $(TAG)-stack .
	bash scripts/modules.sh $(TAG)-stack
else
test-modules: check build
	bash scripts/modules.sh $(TAG)
endif

.PHONY: test-topologies
test-topologies: build
	bash scripts/topology.sh replication
	bash scripts/topology.sh sentinel
	bash scripts/topology.sh cluster
