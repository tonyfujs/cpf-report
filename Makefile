.PHONY: manifest

manifest:
	rsconnect write-manifest quarto -p .venv/bin/python -o ./test-slides.qmd
