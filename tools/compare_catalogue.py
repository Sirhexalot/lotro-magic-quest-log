#!/usr/bin/env python3
"""Compare two catalogue builds field by field.

Two modes:

    compare_catalogue.py --catalogue A --catalogue B
        Two catalogue directories (catalogue.json + detail files). Reports the
        first differences per record and detail field.

    compare_catalogue.py --lua A --lua B
        Two plugin Data directories with Quests_/Deeds_/QuestDetails_*.lua.
        Loads them through lupa and compares the same fields. This is the
        Phase 0 check: a rebuild must not change any field, not merely any byte.

Exit code 0 when both sides agree, 1 otherwise.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

KINDS = ('quests', 'deeds')


def compare_values(a, b, path, diffs, limit):
    if len(diffs) >= limit:
        return
    if type(a) is not type(b) and not (isinstance(a, (int, float)) and isinstance(b, (int, float))):
        diffs.append('%s: type %s != %s' % (path, type(a).__name__, type(b).__name__))
        return
    if isinstance(a, dict):
        for key in sorted(set(a) | set(b)):
            if key not in a:
                diffs.append('%s[%r]: missing left' % (path, key))
            elif key not in b:
                diffs.append('%s[%r]: missing right' % (path, key))
            else:
                compare_values(a[key], b[key], '%s[%r]' % (path, key), diffs, limit)
            if len(diffs) >= limit:
                return
    elif isinstance(a, list):
        if len(a) != len(b):
            diffs.append('%s: length %d != %d' % (path, len(a), len(b)))
        for index, (left, right) in enumerate(zip(a, b)):
            compare_values(left, right, '%s[%d]' % (path, index), diffs, limit)
            if len(diffs) >= limit:
                return
    elif a != b:
        diffs.append('%s: %r != %r' % (path, a, b))


def compare_catalogue(left, right, limit):
    left_dir, right_dir = Path(left), Path(right)
    left_cat = json.loads((left_dir / 'catalogue.json').read_text(encoding='utf-8'))
    right_cat = json.loads((right_dir / 'catalogue.json').read_text(encoding='utf-8'))
    diffs = []
    for locale in LEFT_LOCALES:
        for kind in KINDS:
            a = {entry['id']: entry for entry in left_cat[kind][locale]}
            b = {entry['id']: entry for entry in right_cat[kind][locale]}
            for ident in sorted(set(a) | set(b)):
                if ident not in a:
                    diffs.append('%s/%s/%s: only right' % (locale, kind, ident))
                elif ident not in b:
                    diffs.append('%s/%s/%s: only left' % (locale, kind, ident))
                else:
                    compare_values(a[ident], b[ident], '%s/%s/%s' % (locale, kind, ident),
                                   diffs, limit)
                if len(diffs) >= limit:
                    break
    left_details = load_details(left_dir, left_cat)
    right_details = load_details(right_dir, right_cat)
    for locale in LEFT_LOCALES:
        a, b = left_details.get(locale, {}), right_details.get(locale, {})
        for ident in sorted(set(a) | set(b)):
            if ident not in a:
                diffs.append('%s/details/%s: only right' % (locale, ident))
            elif ident not in b:
                diffs.append('%s/details/%s: only left' % (locale, ident))
            else:
                compare_values(a[ident], b[ident], '%s/details/%s' % (locale, ident), diffs, limit)
            if len(diffs) >= limit:
                break
    return diffs


def load_details(directory, catalogue):
    return {locale: json.loads((directory / name).read_text(encoding='utf-8'))['entries']
            for locale, name in (catalogue.get('detail_files') or {}).items()}


def lua_table(runtime, text):
    runtime.execute(text)
    return runtime.globals().MagicQuestLog.Data


def compare_lua(left, right, limit):
    from lupa.lua51 import LuaRuntime, lua_type  # noqa: PLC0415

    def to_py(value):
        if lua_type(value) != 'table':
            return value
        keys = list(value.keys())
        if keys and all(isinstance(key, int) for key in keys) and sorted(keys) == list(range(1, len(keys) + 1)):
            return [to_py(value[index]) for index in range(1, len(keys) + 1)]
        return {str(key): to_py(item) for key, item in value.items()}

    def records(directory, locale, kind, prefix):
        runtime = LuaRuntime(unpack_returned_tuples=True)
        data = lua_table(runtime, (directory / ('%s_%s.lua' % (prefix, locale))).read_text(encoding='utf-8'))
        return to_py(data['%s_%s' % (kind, locale)])

    def details(directory, locale):
        runtime = LuaRuntime(unpack_returned_tuples=True)
        merged = {}
        for path in sorted(directory.glob('QuestDetails_%s_*.lua' % locale)):
            number = path.stem.rsplit('_', 1)[1]
            data = lua_table(runtime, path.read_text(encoding='utf-8'))
            table = data['questDetails_%s_%s' % (locale, number)]
            if table is not None:
                merged.update(to_py(table))
        return merged

    left, right = Path(left), Path(right)
    diffs = []
    for locale in LEFT_LOCALES:
        for kind, prefix in (('quests', 'Quests'), ('deeds', 'Deeds')):
            a = records(left, locale, kind, prefix)
            b = records(right, locale, kind, prefix)
            for index in range(max(len(a), len(b))):
                if index >= len(a) or index >= len(b):
                    diffs.append('%s/%s[%d]: missing' % (locale, kind, index + 1))
                else:
                    compare_values(a[index], b[index], '%s/%s[%d]' % (locale, kind, index + 1),
                                   diffs, limit)
                if len(diffs) >= limit:
                    return diffs
        a, b = details(left, locale), details(right, locale)
        for ident in sorted(set(a) | set(b), key=str):
            if ident not in a:
                diffs.append('%s/details/%s: only right' % (locale, ident))
            elif ident not in b:
                diffs.append('%s/details/%s: only left' % (locale, ident))
            else:
                compare_values(a[ident], b[ident], '%s/details/%s' % (locale, ident), diffs, limit)
            if len(diffs) >= limit:
                return diffs
    return diffs


LEFT_LOCALES = ('en', 'de', 'fr')


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--catalogue', nargs=2, metavar=('LEFT', 'RIGHT'))
    parser.add_argument('--lua', nargs=2, metavar=('LEFT', 'RIGHT'))
    parser.add_argument('--limit', type=int, default=25)
    args = parser.parse_args()
    if bool(args.catalogue) == bool(args.lua):
        parser.error('give either --catalogue LEFT RIGHT or --lua LEFT RIGHT')
    diffs = (compare_catalogue(*args.catalogue, args.limit) if args.catalogue
             else compare_lua(*args.lua, args.limit))
    for line in diffs:
        print(line)
    if diffs:
        print('%d difference(s) (stopped at %d)' % (len(diffs), args.limit))
        return 1
    print('identical')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
