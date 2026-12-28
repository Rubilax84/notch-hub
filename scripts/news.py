"""What is new in a version, in English only: python3 scripts/news.py <news.md> says whether the file is fit to be given out."""
import sys
import unicodedata
from pathlib import Path


def read(text):
    """The news without the space around them. Only points: a heading would stand there as it is written."""
    lines = [line for line in text.splitlines() if line.strip()]
    if not lines or not all(line.startswith("- ") and line[2:].strip() for line in lines):
        sys.exit('The news are a line or two, each beginning with "- ", and nothing else')
    foreign = sorted({letter for letter in text if letter.isalpha() and not unicodedata.name(letter, "").startswith("LATIN ")})
    if foreign:
        sys.exit(f"The news are in English only, these letters are not: {''.join(foreign)}")
    return text.strip()


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    read(Path(sys.argv[1]).read_text())
