.PHONY: all serve mostlyclean clean

STYLE_SUFFIX := $(shell sha256sum asset/style.css | cut -c 1-8)
STYLE_INTEGRITY := $(shell sha256sum asset/style.css | cut -c 1-64 | xxd -r -p | base64)

PANDOC=pandoc
PANDOC_ARGS=--data-dir="_pandoc" --no-highlight --shift-heading-level-by=1

BUILD_PAGE := $(PANDOC) $(PANDOC_ARGS) --to=html --template="default" \
	--metadata=style_suffix=$(STYLE_SUFFIX) \
	--metadata=style_integrity=$(STYLE_INTEGRITY) \
	--mathml

CONTENT_MDS := $(filter-out content/index.md,$(wildcard content/*.md))
CONTENT_OUTPUT := _output/index.html $(patsubst content/%.md,_output/%/index.html,$(CONTENT_MDS))
BLOG_OUTPUT := $(patsubst blog/%,_output/blog/%/index.html,$(wildcard blog/*))
TEMPLATES := $(wildcard _pandoc/templates/*.*)

TALKS_DIR=talks
# Use find instead of wildcard, as wildcard can't cope with spaces in filenames
TALKS := $(shell find "$(TALKS_DIR)" -path '*/talk.md' | sed 's/ /\\ /g')

ifndef TALKS
$(error No talks found in "$(TALKS_DIR)")
endif

TALK_DATE_LINE := sed '/^date-meta/!d'
BUILD_TALK_BLURB := $(PANDOC) $(PANDOC_ARGS) --to=markdown --template="talk_blurb"
BUILD_TALK_BLURBS := for talk in $(TALKS_DIR)/*/talk.md; do { \
	$(TALK_DATE_LINE) "$$talk";\
	$(BUILD_TALK_BLURB) "$$talk";\
} | sed -z 's/\n/\v/g'; echo ""; done | sort -r | sed 's/^date-meta: [^\v]\+\v//' | sed 's/\v/\n/g'

all: $(CONTENT_OUTPUT) $(BLOG_OUTPUT)
	make -C asset all
	cp asset/*.jpg _output
	cp asset/*.svg _output

	$(RM) _output/style-*.css
	cp asset/style.css "_output/style-$(STYLE_SUFFIX).css"

serve:
	python3 -m http.server --directory _output 8000 --bind 127.0.0.1

_output/blog/%/index.html: blog/%/index.md asset/style.css $(TEMPLATES)
	mkdir -p "_output/blog/$*"
	$(BUILD_PAGE) --output="$@" "$<"

_output/%/index.html: content/%.md asset/style.css $(TEMPLATES)
	mkdir -p "_output/$*"
	$(BUILD_PAGE) --output="$@" "$<"

_output/index.html: content/index.md asset/style.css $(TEMPLATES) $(TALKS)
	mkdir -p "_output"
	{ cat "$<"; printf "\n# Talks\n"; $(BUILD_TALK_BLURBS); } | $(BUILD_PAGE) --output="$@"

mostlyclean:
	$(RM) -r _output

clean:
	make mostlyclean
	make -C asset clean
