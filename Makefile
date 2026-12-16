help:
	@echo "Available targets:"
	@echo "  run        - Bootstrap the full environment (install tools, provision cluster)"
	@echo "  down       - Destroy the cluster and all resources"
	@echo "  push       - Bump patch version, tag, and push to trigger CI"
	@echo "  tools      - Install necessary tools only"
	@echo "  tofu       - Initialize OpenTofu"
	@echo "  apply      - Apply OpenTofu configuration"
	@echo "  seed       - Create the kagent/Substrate Secrets (CA pools, DB passwords, OPENAI_API_KEY)"
	@echo "  fix-egress - Repair nested-Docker egress (Codespaces) and verify nodes"
	@echo "  alwayson-xray  - Give alwayson its x-ray keys (XRAY_ADMIN_TOKEN=...)"
	@echo "  alwayson-publish - Build and push the custom AlwaysOn image"
	@echo "  alwayson-chart-publish - Validate and publish the custom Helm chart"
	@echo "  studio     - Install the AX CLI and AX Studio and (re)start Studio on :8080"

run:
	@bash scripts/setup.sh

tools:
	@curl -fsSL https://get.opentofu.org/install-opentofu.sh | sh -s -- --install-method standalone
	@curl -sS https://webi.sh/k9s | bash
	@ARCH=$$(uname -m | sed 's/x86_64/amd64/;s/aarch64/arm64/'); \
	  OS=$$(uname -s | tr '[:upper:]' '[:lower:]'); \
	  curl -fsSLo /tmp/kind "https://kind.sigs.k8s.io/dl/v0.33.0/kind-$$OS-$$ARCH" && \
	  sudo install -m 0755 /tmp/kind /usr/local/bin/kind && rm -f /tmp/kind

seed:
	@bash scripts/seed.sh

fix-egress:
	@bash scripts/fix-egress.sh
	@bash scripts/fix-egress.sh verify abox

alwayson-xray:
	@bash scripts/alwayson-xray.sh

# Build and publish our customized AlwaysOn image and Helm chart.
# Requires Docker and Helm authentication to GHCR.
# Update the chart and HelmRelease image digests before packaging the chart.
ALWAYSON_SRC ?= https://github.com/ana-ya/alwayson.git\#5fe24c75a0e9c402aab37494e6a313e0353640a0
ALWAYSON_PLATFORM ?= linux/arm64
ALWAYSON_IMAGE ?= ghcr.io/ana-ya/alwayson
ALWAYSON_CHART_REGISTRY ?= oci://ghcr.io/ana-ya/charts
ALWAYSON_IMAGE_VERSION ?= 0.1.6-arm64
ALWAYSON_CHART_VERSION ?= 0.1.5

alwayson-publish:
	docker buildx build --platform $(ALWAYSON_PLATFORM) \
		--build-context 'alwayson=$(ALWAYSON_SRC)' \
		-t $(ALWAYSON_IMAGE):$(ALWAYSON_IMAGE_VERSION) \
		--load alwayson/image
	docker push $(ALWAYSON_IMAGE):$(ALWAYSON_IMAGE_VERSION)
	@echo "Update both Helm image digests from the published OCI index before publishing the chart."
	@echo "Run make alwayson-chart-publish after updating and validating the chart."

alwayson-chart-publish:
	helm lint alwayson/chart
	helm package alwayson/chart --version $(ALWAYSON_CHART_VERSION) -d /tmp
	helm push /tmp/alwayson-$(ALWAYSON_CHART_VERSION).tgz $(ALWAYSON_CHART_REGISTRY)

tofu:
	@cd bootstrap && tofu init

apply:
	@cd bootstrap && tofu apply -auto-approve

down:
	@cd bootstrap && tofu destroy -auto-approve

push:
	@git fetch origin --tags --force
	$(eval TAG=$(shell git tag --list 'v*' | sort -V | tail -1 | sed 's/^v//' || echo "0.0.0"))
	$(eval MAJOR=$(shell echo $(TAG) | cut -d. -f1))
	$(eval MINOR=$(shell echo $(TAG) | cut -d. -f2))
	$(eval PATCH=$(shell echo $(TAG) | cut -d. -f3))
	$(eval NEW_TAG=v$(MAJOR).$(MINOR).$(shell echo $$(($(PATCH)+1))))
	@git tag $(NEW_TAG)
	@git push origin main $(NEW_TAG)
	@echo "Tagged and pushed $(NEW_TAG)"

studio:
	@bash scripts/ax.sh

.PHONY: alwayson-xray alwayson-publish alwayson-chart-publish studio
