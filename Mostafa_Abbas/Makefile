all: programs regress

programs:
	python3 scripts/gen_programs.py

regress: programs
	python3 scripts/test_fp.py
	python3 scripts/regress.py

clean:
	rm -rf build

.PHONY: all programs regress clean
