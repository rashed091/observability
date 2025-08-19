# ============================================================================
# Configuration Variables
# ============================================================================
CERT_DIR := k8s/overlays/dev
TLS_SECRET := tls-auth-local
DOMAIN := auth.local
NAMESPACE := default
OVERLAY := k8s/overlays/dev
PROFILE ?= personal

# Derived paths
CERT_FILE := $(CERT_DIR)/tls.crt
KEY_FILE := $(CERT_DIR)/tls.key

# Colors for output
GREEN := \033[0;32m
YELLOW := \033[1;33m
RED := \033[0;31m
NC := \033[0m # No Color

# ============================================================================
# PHONY Targets
# ============================================================================
.PHONY: up down logs build ps prune \
        start stop restart status addons dashboard tunnel profiles delete clean \
        pods svc deploy kcontext klogs describe overlays remove context ingress \
        dev setup-domain certs secret gateway \
        check-docker check-k8s


# ============================================================================
# Docker Commands (Most Frequent)
# ============================================================================

## 🐳 Start all services with docker-compose
up: check-docker certs
	@echo "$(GREEN)🚀 Starting Docker services...$(NC)"
	docker compose up -d

## 🛑 Stop all docker-compose services
down: check-docker
	@echo "$(YELLOW)🛑 Stopping Docker services...$(NC)"
	docker compose down

## 📋 Show docker-compose logs (follow)
logs: check-docker
	docker compose logs -f

## 🏗️ Build docker images
build: check-docker
	docker compose build

## 📊 Show running containers
ps: check-docker
	docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

## 🧹 Remove unused docker resources
prune: check-docker
	@echo "$(RED)⚠️  This will remove unused containers, networks, and images$(NC)"
	@read -p "Are you sure? [y/N] " -n 1 -r; \
	if [[ $$REPLY =~ ^[Yy]$$ ]]; then \
		echo ""; docker system prune -af --volumes; \
	else \
		echo ""; echo "Cancelled."; \
	fi

# ============================================================================
# Minikube Commands (Most Frequent)
# ============================================================================

## ☸️ Start minikube cluster with addons
start:
	@echo "$(GREEN)🚀 Starting Minikube cluster...$(NC)"
	minikube start -p $(PROFILE) --delete-on-failure
	@$(MAKE) addons
	@$(MAKE) gateway

## 🛑 Stop minikube cluster
stop:
	@echo "$(YELLOW)🛑 Stopping Minikube cluster...$(NC)"
	minikube stop -p $(PROFILE)

## 🔄 Restart minikube cluster
restart:
	@echo "$(YELLOW)🔄 Restarting Minikube cluster...$(NC)"
	minikube stop -p $(PROFILE)
	minikube start -p $(PROFILE)

## 📊 Show cluster and resources status
status:
	@echo "$(GREEN)☸️  Cluster Status:$(NC)"
	@minikube status -p $(PROFILE) || echo "$(RED)Cluster not running$(NC)"
	@echo ""
	@echo "$(GREEN)📦 Pods:$(NC)"
	@kubectl get pods -n $(NAMESPACE) --no-headers 2>/dev/null | wc -l | xargs printf "  %s pods running\n" || echo "  No pods"
	@echo ""
	@echo "$(GREEN)🌐 Services:$(NC)"
	@kubectl get svc -n $(NAMESPACE) --no-headers 2>/dev/null | wc -l | xargs printf "  %s services\n" || echo "  No services"

## 🔧 Enable common minikube addons
addons:
	@echo "$(GREEN)🔌 Enabling addons...$(NC)"
	minikube addons enable ingress -p $(PROFILE)
	minikube addons enable dashboard -p $(PROFILE)
	minikube addons enable metrics-server -p $(PROFILE)
	minikube addons enable default-storageclass -p $(PROFILE)
	minikube addons enable storage-provisioner -p $(PROFILE)

## 🌐 Open minikube dashboard
dashboard:
	minikube dashboard -p $(PROFILE)

## 🔗 Start minikube tunnel (for LoadBalancer services)
tunnel:
	@echo "$(GREEN)🔗 Starting minikube tunnel...$(NC)"
	@echo "$(YELLOW)⚠️  Keep this running in background$(NC)"
	minikube tunnel -p $(PROFILE) --cleanup

## 🔍 List minikube profiles
profiles:
	minikube profile list

## 🗑️ Delete minikube cluster profile
delete:
	minikube delete -p $(PROFILE)

## 🗑️ Minikube clean docker
clean:
	minikube ssh -p $(PROFILE) -- docker system prune -af --volumes

## 🗑️ Minikube nuke all
nuke:
	minikube delete --all

# ============================================================================
# Kubectl Commands (Most Frequent)
# ============================================================================

## 📦 List all pods with status
pods: check-k8s
	kubectl get pods -n $(NAMESPACE) -o wide

## 🌐 List all services
svc: check-k8s
	kubectl get svc -n $(NAMESPACE) -o wide

## 🚀 List all deployments
deploy: check-k8s
	kubectl get deployments -n $(NAMESPACE) -o wide

## 📊 Show current kubectl context
kcontext:
	@echo "$(GREEN)Current context:$(NC) $(shell kubectl config current-context)"

## 📋 Show pod logs (usage: make kubectl-logs POD=pod-name)
klogs: check-k8s
	@if [ -z "$(POD)" ]; then \
		echo "$(RED)Error: POD variable is required$(NC)"; \
		echo "Usage: make kubectl-logs POD=pod-name"; \
		exit 1; \
	fi
	kubectl logs $(POD) -n $(NAMESPACE) -f

## 🔍 Describe pod (usage: make kubectl-describe POD=pod-name)
describe: check-k8s
	@if [ -z "$(POD)" ]; then \
		echo "$(RED)Error: POD variable is required$(NC)"; \
		echo "Usage: make kubectl-describe POD=pod-name"; \
		exit 1; \
	fi
	kubectl describe pod $(POD) -n $(NAMESPACE)

## 🚀 Deploy overlays to kubernetes using kustomize
overlays: check-k8s
	@echo "$(GREEN)🚀 Deploying to Kubernetes...$(NC)"
	kubectl apply -k $(OVERLAY)

## 🧹 Remove certificates and secrets
remove:
	@echo "$(YELLOW)🧹 Cleaning up...$(NC)"
	rm -rf $(CERT_DIR)/tls.*
	kubectl delete secret $(TLS_SECRET) --namespace=$(NAMESPACE) --ignore-not-found

## 📊 context: Show current kubectl context
context:
	@echo "$(GREEN)Current context:$(NC) $(shell kubectl config current-context)"

## 🌐 Show ingress access information
ingress:
	@echo "$(YELLOW)🔍 Current Status:$(NC)"
	@kubectl get ingress -n $(NAMESPACE) 2>/dev/null || echo "  No ingress found"

## Kill cluster-scoped webhooks that often block deletion
webhook:
	kubectl delete validatingwebhookconfiguration ingress-nginx-admission --ignore-not-found
	kubectl delete mutatingwebhookconfiguration ingress-nginx-admission --ignore-not-found

# ============================================================================
# Skaffold Commands (Most Frequent)
# ============================================================================

## 🚧 Start development loop with hot reload
dev: check-docker check-k8s
	@echo "$(GREEN)🚧 Starting Skaffold dev loop...$(NC)"
	skaffold dev --watch-poll-interval=10000


# ============================================================================
# Health Checks
# ============================================================================

check-docker:
	@docker info >/dev/null 2>&1 || (echo "$(RED)❌ Docker is not running$(NC)" && exit 1)

check-k8s:
	@kubectl cluster-info >/dev/null 2>&1 || (echo "$(RED)❌ Kubernetes not accessible$(NC)" && exit 1)


# ============================================================================
# Utility Commands
# ============================================================================

## 🌐 setup-domain: Add auth.local to /etc/hosts
setup-domain:
	@echo "$(GREEN)🌐 Setting up domain...$(NC)"
	@MINIKUBE_IP=$$(minikube ip -p $(PROFILE) 2>/dev/null || echo "192.168.49.2"); \
	if ! grep -q "auth.local" /etc/hosts; then \
		echo "$(YELLOW)Adding auth.local to /etc/hosts (requires sudo)$(NC)"; \
		echo "$$MINIKUBE_IP auth.local" | sudo tee -a /etc/hosts; \
	else \
		echo "$(GREEN)✅ auth.local already in /etc/hosts$(NC)"; \
	fi

## 🔧 certs: Generate TLS certificates using mkcert
certs:
	@if [ ! -d "certs" ] || [ ! -f "certs/tls.crt" ] || [ ! -f "certs/tls.key" ]; then \
		echo "$(GREEN)📜 Creating certificates...$(NC)"; \
		mkdir -p certs; \
		mkcert -cert-file=certs/tls.crt -key-file=certs/tls.key $(DOMAIN) localhost 127.0.0.1 ::1; \
		echo "$(GREEN)📋 Copying certificates to backend directory...$(NC)"; \
		mkdir -p backend/certs; \
		cp certs/tls.crt certs/tls.key backend/certs/; \
		echo "$(GREEN)📋 Copying certificates to k8s dev overlays...$(NC)"; \
		mkdir -p $(CERT_DIR); \
		cp certs/tls.crt certs/tls.key $(CERT_DIR)/; \
	else \
		echo "$(GREEN)✅ Certificates already exist$(NC)"; \
	fi

## 🔒 secret: Create kubernetes TLS secret
secret: check-k8s certs
	@echo "$(GREEN)🔒 Creating TLS secret...$(NC)"
	kubectl delete secret $(TLS_SECRET) --namespace=$(NAMESPACE) --ignore-not-found
	kubectl create secret tls $(TLS_SECRET) \
		--cert=$(CERT_FILE) \
		--key=$(KEY_FILE) \
		--namespace=$(NAMESPACE)

## 🌐 gateway-crds: Install Gateway API CRDs
gateway: check-k8s
	@echo "$(GREEN)🌐 Installing Gateway API CRDs...$(NC)"
	@kubectl get crd gateways.gateway.networking.k8s.io >/dev/null 2>&1 && \
		echo "$(GREEN)✅ Gateway API CRDs already installed$(NC)" || \
		(echo "$(YELLOW)📦 Installing Gateway API CRDs...$(NC)" && \
		kubectl apply -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.3.0/standard-install.yaml)
