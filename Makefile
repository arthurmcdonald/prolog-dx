SWIPL ?= swipl
PORT  ?= 8080

.PHONY: run run-fake data smoke docker docker-run test

run-fake:
	$(SWIPL) prolog/server.pl --port=$(PORT) --kb=data/toy/toy_kb.pl

data: ## download Hetionet files and build data/kb/hetionet_kb.pl
	bash scripts/fetch_data.sh
	python3 scripts/etl_hetionet.py

docker:
	docker build -t prolog-dx .

docker-run: ## run the image locally: loopback only, read-only, no capabilities
	docker run --rm -p 127.0.0.1:$(PORT):8080 \
	  --read-only --tmpfs /tmp \
	  --cap-drop ALL --security-opt no-new-privileges \
	  prolog-dx

run: data/kb/hetionet_kb.pl
	$(SWIPL) prolog/server.pl --port=$(PORT) --kb=data/kb/hetionet_kb.pl

data/kb/hetionet_kb.pl:
	$(MAKE) data

test:
	$(SWIPL) -g run_tests -t halt tests/test_dx.pl

smoke: ## with the server running: hit each endpoint
	curl -s localhost:$(PORT)/api/health; echo
	curl -s 'localhost:$(PORT)/api/symptoms?q=fev'; echo
	curl -s -X POST localhost:$(PORT)/api/diagnose \
	  -H 'content-type: application/json' \
	  -d '{"present":["fever","cough","sore throat"],"absent":["headache"],"limit":3}'; echo
