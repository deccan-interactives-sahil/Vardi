import json
from pathlib import Path

root = Path(__file__).resolve().parent.parent
rows = [
    line.split('|')
    for line in (root / 'tool/ui_translations.tsv').read_text().splitlines()
    if line.strip()
]
for column, locale in enumerate(('en', 'hi', 'mr')):
    catalog = {'@@locale': locale}
    for row in rows:
        if len(row) != 3:
            raise ValueError(row)
        catalog[row[0]] = row[column]
    output = root / 'assets/l10n' / f'app_{locale}.arb'
    output.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + '\n')
