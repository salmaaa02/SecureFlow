.PHONY: help install test run scan scan-image build tf-check

help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-12s %s\n", $$1, $$2}'

install: ## Install dev dependencies
	pip install -r requirements-dev.txt

test: ## Run unit tests with coverage
	pytest --cov=app --cov-report=term-missing

run: ## Run the API locally on :8080
	API_TOKEN=dev-only ENABLE_DOCS=true uvicorn app.main:app --port 8080 --reload

build: ## Build the container image
	docker build -t secureflow:local .

scan: ## Run the security gates locally (Docker required)
	./scripts/local-scan.sh

scan-image: ## Security gates + image build and scan
	./scripts/local-scan.sh --image

tf-check: ## terraform fmt + validate
	cd terraform && terraform fmt -check -recursive && terraform init -backend=false -input=false && terraform validate
