PYTHON ?= python
IMAGE ?= micro-tareas
VERSION ?= 0.1.0

.DEFAULT_GOAL := help
.PHONY: help test lint run docker-build docker-run helm-lint helm-template cluster argocd bootstrap demo clean

help:
	@printf '%s\n' \
	  'test | lint | run           Pruebas, Ruff y servidor local' \
	  'docker-build | docker-run  Construir y ejecutar la imagen' \
	  'helm-lint | helm-template  Validar y renderizar los tres perfiles' \
	  'cluster | argocd           Crear kind e instalar Argo CD' \
	  'bootstrap | demo           Registrar apps y consultar /version' \
	  'clean                      Eliminar el clúster local de la actividad'

test:
	$(PYTHON) -m pytest -q

lint:
	$(PYTHON) -m ruff check .

run:
	$(PYTHON) -m app.main

docker-build:
	docker build --build-arg APP_VERSION=$(VERSION) -t $(IMAGE):$(VERSION) .

docker-run:
	docker run --rm -p 127.0.0.1:8000:8000 $(IMAGE):$(VERSION)

helm-lint:
	helm lint helm/micro
	helm lint helm/micro -f helm/micro/values-dev.yaml
	helm lint helm/micro -f helm/micro/values-prod.yaml

helm-template:
	helm template micro helm/micro
	helm template micro-dev helm/micro -f helm/micro/values-dev.yaml
	helm template micro-prod helm/micro -f helm/micro/values-prod.yaml

cluster:
	bash scripts/01-create-cluster.sh

argocd:
	bash scripts/02-install-argocd.sh

bootstrap:
	bash scripts/03-bootstrap-apps.sh

demo:
	bash scripts/04-demo.sh

clean:
	bash scripts/99-cleanup.sh
