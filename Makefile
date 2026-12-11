.PHONY: help test precompile smoke build doc shell clean

help:
	@echo "Targets:"
	@echo "  test       run the in-process TestClient suite (pixi run test)"
	@echo "  precompile precompile src/nova_oauth into nova_oauth.mojoc"
	@echo "  smoke      build + run the demo server (blocking, :8080)"
	@echo "  build      build the conda package with rattler-build"
	@echo "  doc        serve the docs site (mkdocs)"
	@echo "  shell      open the pixi environment shell"
	@echo "  clean      remove build artifacts and databases"

test:
	pixi run test

precompile:
	pixi run precompile

smoke:
	pixi run smoke

build:
	pixi run build

doc:
	mkdocs serve

shell:
	pixi shell

clean:
	rm -rf output/ *.mojoc oauth.db oauth_demo __pycache__/
