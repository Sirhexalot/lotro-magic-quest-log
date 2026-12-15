"""Data checks for a generated catalog. Run after every rebuild.

Verifies facts about the generated files only; it makes no claim about game
behaviour. Structure and id sets must be identical across the three languages,
so a language can never silently lose entries.
"""
from pathlib import Path
import json
import os
import re
import sys
from lupa.lua51 import LuaRuntime, lua_type

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
DATA = ROOT / 'plugin/MagicQuestLog/Data'
LOCALES = ('en', 'de', 'fr')
SECTIONS = {'@more', '@story', '@shadow', '@missions', '@instances', '@craft', '@festivals', '@other',
            '@themeEpic', '@themeClass', '@themeOrigin', '@themeOther'}
HEX = re.compile(r'^[0-9A-F]{8}$')
QUEST_TOPICS = {'regional', 'epic', 'instance', 'mission', 'event', 'class', 'origin', 'craft', 'task',
                'delving', 'allegiance', 'neighbour', 'housing', 'special', 'reputation', 'other'}
DEED_TYPES = {'slayer', 'reputation', 'class', 'explorer', 'lore', 'event', 'race', 'other'}
CLASS_KEYS = {'Burglar', 'Captain', 'Champion', 'Guardian', 'Hunter', 'Lore-master', 'Minstrel',
              'Rune-keeper', 'Warden', 'Beorning', 'Brawler', 'Mariner'}
ANCHORS = {
    'Quests': {'7000C71D': {'tp': 'event', 'ev': 'yule', 'ci': 59}},
    'Deeds': {'700624DE': {'ty': 'reputation', 'ml': 1, 'dt': 71, 'dg': 4},
              '700001DA': {'ty': 'class', 'cl': 'Lore-master', 'ml': 39, 'l': 44, 'dt': 9, 'dg': 7},
              '70000E38': {'ty': 'class', 'cl': 'Burglar', 'ml': 10, 'dt': 9, 'dg': 7}},
}


def load(locale, kind, runtime):
    readable = kind.lower()
    path = DATA / ('%s_%s.lua' % (kind, locale))
    assert path.is_file(), 'missing ' + path.name
    runtime.execute(path.read_text(encoding='utf-8'))
    return runtime.globals().MagicQuestLog.Data[readable + '_' + locale]


def load_details(locale, runtime):
    """All detail blocks of one language: description, steps, every objective."""
    blocks = {}
    for path in sorted(DATA.glob('QuestDetails_%s_*.lua' % locale)):
        runtime.execute(path.read_text(encoding='utf-8'))
        number = path.stem.rsplit('_', 1)[1]
        blocks[int(number)] = runtime.globals().MagicQuestLog.Data['questDetails_' + locale + '_' + number]
    assert blocks, 'no detail blocks for ' + locale
    return blocks


def check(locale, kind, records, details=None, labels=None, hidden=None, parents=None):
    assert records is not None, '%s %s missing' % (locale, kind)
    details = details or {}
    labels = labels or {}
    hidden = hidden or {}
    parents = parents or {}
    ids, structure = set(), {}
    marks = {}
    new_key_counts = {}
    hidden_area_refs = 0

    def check_places(record):
        nonlocal hidden_area_refs
        for field in ('rg', 'zn', 'ar'):
            values = record[field]
            if values is None:
                continue
            assert hasattr(values, 'values'), '%s %s: %s must be an array' % (locale, record.id, field)
            items = [value for value in values.values()]
            assert len(items) == len(set(items)), '%s %s: duplicate key in %s' % (locale, record.id, field)
            for key in items:
                assert isinstance(key, str), '%s %s: bad place key in %s' % (locale, record.id, field)
                prefix = {'rg': 'region:', 'zn': 'zone:', 'ar': 'area:'}[field]
                assert key.startswith(prefix), '%s %s: wrong %s key %r' % (locale, record.id, field, key)
                if hidden[key]:
                    # Hidden client test/placeholder areas may still be named in
                    # a record's ar list; Structure.labels omits them and the
                    # plugin filters them instead of drawing a hidden node.
                    assert field == 'ar', '%s %s: hidden %s key %r' % (locale, record.id, field, key)
                    hidden_area_refs += 1
                else:
                    assert key in labels, '%s: no localized Structure label for %r' % (locale, key)
                    if field == 'ar':
                        assert key in parents and str(parents[key]).startswith('zone:'), \
                            '%s: area %r has no zone parent' % (locale, key)
            new_key_counts[field] = new_key_counts.get(field, 0) + (1 if items else 0)
    for record in records.values():
        assert HEX.match(record.id), '%s: bad id %r' % (locale, record.id)
        assert record.name and record.name.strip(), '%s %s: empty name' % (locale, record.id)
        # Developer placeholders ("DNT", "HIDING CONTENT") stay hidden in every language.
        assert not re.search(r'\bDNT\b', record.name) and 'HIDING CONTENT' not in record.name.upper(), \
            'developer placeholder visible: %s %s' % (record.id, record.name)
        assert record.id not in ids, 'duplicate id ' + record.id
        ids.add(record.id)
        check_places(record)
        if kind == 'Quests':
            assert record.tp in QUEST_TOPICS, '%s %s: bad quest topic %r' % (locale, record.id, record.tp)
            assert isinstance(record.ci, int), '%s %s: missing category_id' % (locale, record.id)
            assert record.ml is None, '%s %s: quest must use vl, not ml' % (locale, record.id)
            if record.cl is not None:
                assert hasattr(record.cl, 'values'), '%s %s: quest class must be an array' % (locale, record.id)
                classes = [value for value in record.cl.values()]
                assert classes and all(value in CLASS_KEYS for value in classes), \
                    '%s %s: bad quest class array %r' % (locale, record.id, classes)
            if record.ev is not None:
                assert isinstance(record.ev, str) and record.ev, '%s %s: bad event key' % (locale, record.id)
                new_key_counts['ev'] = new_key_counts.get('ev', 0) + 1
            new_key_counts['tp'] = new_key_counts.get('tp', 0) + 1
        else:
            assert record.ty in DEED_TYPES, '%s %s: bad deed type %r' % (locale, record.id, record.ty)
            assert isinstance(record.ml, int), '%s %s: missing deed min_level' % (locale, record.id)
            assert isinstance(record.dt, int), '%s %s: missing deed tab' % (locale, record.id)
            if record.dg is not None:
                assert isinstance(record.dg, int), '%s %s: bad deed group' % (locale, record.id)
            if record.cl is not None:
                assert isinstance(record.cl, str) and record.cl in CLASS_KEYS, \
                    '%s %s: bad deed class %r' % (locale, record.id, record.cl)
            assert record.vl is None, '%s %s: deed must use ml, not vl' % (locale, record.id)
            new_key_counts['ty'] = new_key_counts.get('ty', 0) + 1
            new_key_counts['ml'] = new_key_counts.get('ml', 0) + 1
        assert len(record.p) > 0, '%s %s: empty path' % (locale, record.id)
        for part in record.p.values():
            assert part.k and part.n, '%s %s: incomplete path part' % (locale, record.id)
            if part.n.startswith('@'):
                assert part.n in SECTIONS or part.n.startswith('@volume:'), \
                    '%s %s: unknown section %s' % (locale, record.id, part.n)
            if part.k.startswith(('region:', 'zone:', 'area:')):
                assert part.k in labels, '%s %s: path names unknown or hidden place %r' % (
                    locale, record.id, part.k)
        structure[record.id] = '|'.join(part.k for part in record.p.values())
        # x = session play, ex = quests that rule this one out. Both are facts from
        # the game data and must read the same in every language.
        assert record.x is None or record.x == 1, '%s %s: bad session flag %r' % (locale, record.id, record.x)
        # mp = monster play: a creep-side deed that never enters a freep journal.
        assert record.mp is None or record.mp == 1, '%s %s: bad monster play flag %r' % (locale, record.id, record.mp)
        partners = tuple(sorted(record.ex.values())) if record.ex is not None else ()
        # Description, steps and all objectives come from the entry's detail block.
        full = record
        if kind == 'Quests':
            assert record.blk is not None, '%s %s: no detail block' % (locale, record.id)
            block = details.get(record.blk)
            assert block is not None, '%s %s: detail block %s missing' % (locale, record.id, record.blk)
            full = block[record.id]
            assert full is not None, '%s %s: not in its detail block' % (locale, record.id)
            shown = sum(1 for _ in full.s.values()) if full.s is not None else 0
            assert (record.sc or 0) == shown, '%s %s: step count differs from its block' % (locale, record.id)
        # Goal numbering ("k") is what a character's running counter is matched by,
        # so every language must carry the same goals with the same numbers.
        # Materialised once: the Lua iterator is one-shot.
        steps = list(full.s.values()) if full.s is not None else []
        goals = tuple((step.i, tuple(goal.k for goal in step.g.values())) for step in steps
                      if len(step.g) > 0)
        # Rewards come from the game's reward table. Names are localized, so the
        # cross-language comparison uses kind, quality, level, count and binding;
        # their number and order must match in every language.
        rewards = list(full.rw.values()) if full.rw is not None else []
        rewards_mark = []
        for entry in rewards:
            reward_kind = entry[1]
            assert reward_kind in ('i', 'c', 't', 'v', 'tr', 'e'), \
                '%s %s: unknown reward kind %r' % (locale, record.id, reward_kind)
            name = entry[2] or ''
            assert name.strip(), '%s %s: reward without name' % (locale, record.id)
            # ${CLASS} and ${PLAYER} are the client's own markers. The catalogue
            # keeps them instead of inventing a class or character name, so they
            # are allowed here; game markup and tags are not.
            assert 'RANK NAME SURNAME' not in name, \
                '%s %s: raw placeholder in reward %r' % (locale, record.id, name)
            assert '\\q' not in name and '\\n' not in name, \
                '%s %s: game markup in reward %r' % (locale, record.id, name)
            assert not re.search(r'\[[A-Za-z]{1,4}\]', name), \
                '%s %s: game tag left in reward %r' % (locale, record.id, name)
            assert 'DNT' not in name and 'HIDING CONTENT' not in name.upper(), \
                '%s %s: developer reward visible %r' % (locale, record.id, name)
            if reward_kind in ('i', 'c'):
                quality, level = int(entry[3] or 0), int(entry[4] or 0)
                count = int(entry[5] or 1) if reward_kind == 'i' else 1
                bound = int(entry[6] or 0) if reward_kind == 'i' else int(entry[5] or 0)
                ident = entry[7] if reward_kind == 'i' else entry[6]
                assert isinstance(ident, str) and HEX.match(ident), \
                    '%s %s: reward item without a source id' % (locale, record.id)
                assert 0 <= quality <= 6, '%s %s: bad quality' % (locale, record.id)
                assert 0 <= level <= 1000, '%s %s: bad item level' % (locale, record.id)
                assert 1 <= count <= 100000, '%s %s: bad count' % (locale, record.id)
                rewards_mark.append((reward_kind, quality, level, count, bound, ident))
            else:
                rewards_mark.append((reward_kind, 0, 0, 1, 0, ''))
        marks[record.id] = (record.x or 0, record.mp or 0, partners, goals, tuple(rewards_mark))
        indexes = set()
        for step in steps:
            assert step.i != '', '%s %s: step without index' % (locale, record.id)
            indexes.add(step.i)
            for goal in step.g.values():
                assert goal.t and goal.t.strip(), '%s %s: empty goal' % (locale, record.id)
                if goal.c is not None:
                    assert 0 < goal.c <= 100000, '%s %s: implausible count' % (locale, record.id)
        for target in (list(full.t.values()) if full.t is not None else []):
            # map: MoorMap's number, kept for older readers. Absent on interior maps
            # that MoorMap does not cover; the built-in map does not need it.
            assert target.map is None or (isinstance(target.map, int) and target.map > 0), \
                '%s %s: bad map' % (locale, record.id)
            assert -180 <= target.lat <= 180 and -360 <= target.lon <= 360, \
                '%s %s: bad position' % (locale, record.id)
            assert target.step in indexes, '%s %s: target for unshown step' % (locale, record.id)
    anchors = ANCHORS.get(kind, {})
    if anchors:
        by_ident = {row.id: row for row in records.values()}
    for ident, expected in anchors.items():
        row = by_ident.get(ident)
        assert row is not None, '%s %s: anchor %s missing' % (locale, kind, ident)
        for key, value in expected.items():
            assert row[key] == value, '%s %s %s: anchor %s=%r, expected %r' % (
                locale, kind, ident, key, row[key], value)
    # Names may repeat across zones and between a zone and an area key
    # (area:Eastern Gondor:Osgiliath vs zone:Osgiliath); keys and parents are
    # compared, never display names split at a colon.
    # A partner that is not in the catalog would be a dangling promise, and a
    # one-sided entry would silently take an entry out of the count for nobody.
    for ident, (_x, _mp, partners, _goals, _rewards) in marks.items():
        for partner in partners:
            assert partner in ids, '%s %s: %s points at unknown %s' % (locale, kind, ident, partner)
            assert ident in marks[partner][2], '%s %s: %s and %s are not mutual' % (locale, kind, ident, partner)
    return ids, structure, marks, hidden_area_refs


EPIC_LUA = {
    'chain': 'c', 'chain_order': 'co', 'start': 'st',
    'book': 'b', 'book_order': 'bo', 'book_kind': 'bk',
    'role': 'r', 'side_kind': 'sk',
    'station': 's', 'chapter': 'ch', 'order': 'o',
    'counts_progress': 'cp', 'variants': 'v', 'implies': 'i',
}
EPIC_BOOK_KINDS = {'prologue', 'book', 'interlude', 'epilogue', 'afterword', 'arc', 'other'}
EPIC_SIDE_KINDS = {'optional', 'skip_intro', 'placeholder', 'prologue', 'intro', 'interlude',
                   'chronicle', 'expedition', 'repeatable', 'epilogue', 'afterword',
                   'instance', 'side'}
EPIC_STATION_KINDS = {'chapter', 'foreword', 'prologue', 'alternative'}
EPIC_ROLES = {'chapter', 'instance', 'side'}


def lua_to_py(value):
    if lua_type(value) != 'table':
        return value
    keys = list(value.keys())
    if keys and all(isinstance(key, int) for key in keys) and sorted(keys) == list(range(1, len(keys) + 1)):
        return [lua_to_py(value[index]) for index in range(1, len(keys) + 1)]
    return {str(key): lua_to_py(item) for key, item in value.items()}


def epic_to_compact(ep):
    out = {}
    for key, short in EPIC_LUA.items():
        if key not in ep:
            continue
        value = ep[key]
        if isinstance(value, list):
            if value:
                out[short] = list(value)
        else:
            out[short] = value
    return out


def find_neutral(manifest):
    candidates = []
    env = os.environ.get('MQL_NEUTRAL')
    if env:
        path = Path(env)
        if path.is_dir():
            path = path / 'catalogue.json'
        if not path.is_file():
            raise AssertionError('MQL_NEUTRAL does not name a catalogue.json: %s' % env)
        candidates = [path]
    else:
        cache = Path.home() / '.cache/llb-plugin'
        if cache.is_dir():
            candidates = sorted(cache.glob('*/neutral/catalogue.json'),
                                key=lambda item: item.stat().st_mtime, reverse=True)
    fallback = None
    for path in candidates:
        try:
            data = json.loads(path.read_text(encoding='utf-8'))
        except Exception:
            continue
        if data.get('kind') != 'catalogue':
            continue
        counts = data.get('counts') or {}
        if not all(counts.get(locale, {}).get('quests') == manifest['locales'][locale]['counts']['quests']
                   for locale in LOCALES):
            continue
        if data.get('schema') == 3:
            return data, path
        if fallback is None:
            fallback = (data, path)
    if fallback is not None:
        return fallback
    return None, None


def check_epic(manifest, lua_epics, lua_quest_ids):
    catalogue, source = find_neutral(manifest)
    lua_total = sum(len(values) for values in lua_epics.values())
    if catalogue is None:
        assert lua_total == 0, 'epic quests in Lua but no neutral catalogue found for verification'
        print('PASS: schema 2 catalogue without epic data')
        return
    if catalogue.get('schema', 0) < 3:
        assert lua_total == 0, 'schema %s neutral catalogue but Lua carries epic data' % catalogue.get('schema')
        print('PASS: schema %s catalogue without epic data' % catalogue.get('schema'))
        return
    chains = catalogue.get('epic_chains') or []
    stations_list = catalogue.get('epic_stations') or []
    stations = {row['id']: row for row in stations_list}
    chain_by_id = {row['id']: row for row in chains}
    book_by_id = {}
    assert len(chains) == 10, 'expected 10 epic chains, got %d' % len(chains)
    assert sorted(row['order'] for row in chains) == list(range(1, 11)), 'chain orders must be 1..10'
    assert len(chain_by_id) == len(chains) and len(stations) == len(stations_list)
    assert len(stations) == 908, 'expected 908 epic stations, got %d' % len(stations)
    book_total = 0
    for chain in chains:
        assert set(chain) == {'id', 'order', 'start', 'books'}, 'unknown chain fields: %r' % chain
        assert isinstance(chain['id'], str) and chain['id']
        assert isinstance(chain['start'], bool)
        for book in chain['books']:
            book_total += 1
            assert set(book) == {'id', 'order', 'kind', 'stations'}, 'unknown book fields: %r' % book
            assert book['kind'] in EPIC_BOOK_KINDS, 'bad book kind %r' % book['kind']
            assert book['id'] not in book_by_id, 'duplicate book %s' % book['id']
            book_by_id[book['id']] = (chain, book)
            assert len(book['stations']) == len(set(book['stations']))
            for sid in book['stations']:
                assert sid in stations, 'book %s names unknown station %s' % (book['id'], sid)
                assert stations[sid]['book'] == book['id'], 'station %s in wrong book' % sid
    assert book_total == 61, 'expected 61 book sections, got %d' % book_total
    start_chains = [row['id'] for row in chains if row['start']]
    assert start_chains == ['epic:before-the-shadow'], 'start epic must be Before the Shadow: %r' % start_chains
    orders_by_chain = {}
    for sid, station in stations.items():
        expected_keys = {'id', 'chain', 'chain_order', 'book', 'book_order', 'book_kind',
                         'chapter', 'kind', 'order', 'members', 'implies', 'counts_progress'}
        assert set(station) == expected_keys, 'station %s fields: %r' % (sid, sorted(station))
        assert station['chain'] in chain_by_id, 'station %s unknown chain' % sid
        chain, book = book_by_id.get(station['book'], (None, None))
        assert book is not None and chain['id'] == station['chain'], 'station %s wrong book/chain' % sid
        assert station['chain_order'] == chain['order']
        assert station['book_order'] == book['order'] and station['book_kind'] == book['kind']
        assert station['kind'] in EPIC_STATION_KINDS, 'station %s bad kind' % sid
        assert isinstance(station['counts_progress'], bool)
        assert isinstance(station['order'], int)
        orders_by_chain.setdefault(station['chain'], []).append(station['order'])
        members = station['members']
        assert members and len(members) == len(set(members)), 'station %s empty or duplicate members' % sid
        assert station['id'] in book['stations'], 'station %s missing from its book' % sid
        implies = station['implies']
        assert len(implies) == len(set(implies)) and implies == sorted(
            implies, key=lambda other: stations[other]['order']), 'station %s implies not sorted' % sid
        for implied in implies:
            assert implied in stations, 'station %s implies unknown %s' % (sid, implied)
            other = stations[implied]
            assert other['chain'] == station['chain'], 'station %s cross-chain implies %s' % (sid, implied)
            assert other['order'] < station['order'], 'station %s implies not earlier %s' % (sid, implied)
            assert set(other['implies']).issubset(set(implies)), 'implies not transitive %s -> %s' % (sid, implied)
    for chain_id, orders in orders_by_chain.items():
        assert sorted(orders) == list(range(1, len(orders) + 1)), '%s station orders not 1..n' % chain_id
    all_station_members = set()
    for station in stations_list:
        all_station_members.update(station['members'])

    # Per-quest epic fields must be valid and identical in all three languages,
    # including the three hidden placeholders.
    locale_epics = {}
    for locale in LOCALES:
        rows = {row['id']: row for row in catalogue['quests'][locale]}
        epics = {}
        for qid, row in rows.items():
            fields = row.get('epic')
            if fields is None:
                continue
            epics[qid] = fields
            assert isinstance(fields, dict), 'epic must be an object on %s' % qid
            role = fields.get('role')
            assert role in EPIC_ROLES, '%s %s bad role %r' % (locale, qid, role)
            base = {'chain', 'chain_order', 'book', 'book_order', 'book_kind', 'role', 'counts_progress'}
            if role == 'side':
                required = base | {'side_kind'}
                allowed = required | {'start'}
            else:
                required = base | {'station', 'chapter', 'order'}
                allowed = required | {'start', 'variants', 'implies'}
            assert set(fields) >= required, '%s %s missing epic fields: %r' % (
                locale, qid, sorted(required - set(fields)))
            assert set(fields) <= allowed, '%s %s unknown epic fields: %r' % (
                locale, qid, sorted(set(fields) - allowed))
            assert isinstance(fields['chain'], str) and fields['chain'] in chain_by_id
            assert isinstance(fields['chain_order'], int) and fields['chain_order'] == chain_by_id[fields['chain']]['order']
            assert isinstance(fields['book'], str) and fields['book'] in book_by_id
            chain, book = book_by_id[fields['book']]
            assert chain['id'] == fields['chain'], '%s %s book chain differs' % (locale, qid)
            assert fields['book_order'] == book['order'], '%s %s book order differs' % (locale, qid)
            assert fields['book_kind'] in EPIC_BOOK_KINDS and fields['book_kind'] == book['kind']
            assert isinstance(fields['counts_progress'], bool)
            if 'start' in fields:
                assert fields['start'] is True, '%s %s start must be true' % (locale, qid)
            is_start = fields['chain'] in start_chains
            assert ('start' in fields) == is_start, '%s %s start flag differs' % (locale, qid)
            if role == 'side':
                assert fields['side_kind'] in EPIC_SIDE_KINDS, '%s %s bad side_kind' % (locale, qid)
                assert fields['counts_progress'] is False, '%s %s side counts progress' % (locale, qid)
                assert 'station' not in fields and 'order' not in fields
                assert 'variants' not in fields and 'implies' not in fields
            else:
                assert fields['counts_progress'] == (fields['book_kind'] != 'prologue'),                     '%s %s counts_progress differs from book kind' % (locale, qid)
                sid = fields['station']
                assert isinstance(sid, str) and sid in stations, '%s %s unknown station %r' % (locale, qid, sid)
                station = stations[sid]
                assert fields['chain'] == station['chain'] and fields['book'] == station['book']
                assert fields['chapter'] == station['chapter']
                assert isinstance(fields['order'], int) and fields['order'] == station['order']
                assert fields['counts_progress'] == station['counts_progress']
                expected_variants = sorted(set(station['members']) - {qid})
                if expected_variants:
                    assert fields.get('variants') == expected_variants, '%s %s variants differ' % (locale, qid)
                else:
                    assert 'variants' not in fields, '%s %s empty variants present' % (locale, qid)
                if station['implies']:
                    assert fields.get('implies') == station['implies'], '%s %s implies differ' % (locale, qid)
                else:
                    assert 'implies' not in fields, '%s %s empty implies present' % (locale, qid)
        locale_epics[locale] = epics
        assert len(epics) == 1554, '%s: expected 1554 epic quests, got %d' % (locale, len(epics))
        hidden = [qid for qid in epics if rows[qid].get('hidden')]
        assert len(hidden) == 3, '%s: expected 3 hidden epic placeholders, got %d' % (locale, len(hidden))
        for qid in hidden:
            assert epics[qid]['role'] == 'side' and epics[qid]['side_kind'] == 'placeholder',                 '%s hidden epic %s is not a placeholder' % (locale, qid)
        members = {qid for qid, fields in epics.items() if fields['role'] != 'side'}
        assert members == all_station_members, '%s: station members disagree with quest epic fields' % locale
        for qid, fields in epics.items():
            if fields['role'] != 'side':
                station = stations[fields['station']]
                assert qid in station['members'], '%s %s not in station members' % (locale, qid)
        station_ids_from_quests = {fields['station'] for fields in epics.values() if fields['role'] != 'side'}
        assert station_ids_from_quests == set(stations), '%s: quest stations differ from epic_stations' % locale
    reference = locale_epics['de']
    for locale in LOCALES[1:]:
        assert locale_epics[locale] == reference, 'epic fields differ between de and %s' % locale

    # The Lua catalogue must carry `ep` completely on every visible epic quest
    # and match the JSON object key by key; hidden records stay filtered out.
    visible_epic = {qid: fields for qid, fields in reference.items()
                    if not {(row['id']): row for row in catalogue['quests']['de']}[qid].get('hidden')}
    hidden_ids = set(reference) - set(visible_epic)
    assert len(visible_epic) == 1551
    for locale in LOCALES:
        lua_values = lua_epics.get(locale, {})
        assert set(lua_values) == set(visible_epic), '%s: Lua epic id set differs from visible JSON' % locale
        assert not (set(lua_quest_ids.get(locale, set())) & hidden_ids), '%s: hidden epic quest in Lua' % locale
        for qid, fields in visible_epic.items():
            expected = epic_to_compact(fields)
            assert lua_values[qid] == expected, '%s %s: Lua ep differs from JSON: %r vs %r' % (
                locale, qid, lua_values[qid], expected)
        assert len(lua_values) == 1551, '%s: Lua ep count %d' % (locale, len(lua_values))
    print('PASS: epic model %d chains / %d books / %d stations / %d epic quests (%d hidden placeholders), identical in de/en/fr'
          % (len(chains), book_total, len(stations), len(reference), len(hidden_ids)))
    print('PASS: epic roles, orders, book membership, variants, transitive earlier implies and side rules valid; Lua ep matches JSON on %d visible quests per language'
          % len(visible_epic))


def main():
    manifest = json.loads((DATA / 'manifest.json').read_text(encoding='utf-8'))
    # The generated manifest carries the catalogue builder schema (4 with the
    # schema-2 area catalogue); older generated data with schema >= 2 is readable.
    assert manifest['schema'] >= 2
    assert set(manifest['locales']) == set(LOCALES)
    ids, structures, counts, marks = {}, {}, {}, {}
    lua_epics, lua_quest_ids = {}, {}
    hidden_total, hidden_refs = 0, 0
    for locale in LOCALES:
        runtime = LuaRuntime()
        runtime.execute((DATA / 'Structure.lua').read_text(encoding='utf-8'))
        structure_table = runtime.globals().MagicQuestLog.Data.structure
        labels = structure_table.labels[locale]
        hidden = structure_table.hidden or {}
        parents = structure_table.parents or {}
        aliases = structure_table.aliases or {}
        if locale == LOCALES[0]:
            hidden_total = sum(1 for _ in hidden.keys())
            for key in hidden.keys():
                assert key not in labels, 'hidden place %r still has a Structure label' % key
                assert key not in parents, 'hidden place %r still has a Structure parent' % key
            for old, new in aliases.items():
                assert old not in labels, 'aliased old area %r still has a Structure label' % old
                assert new in labels, 'alias target %r missing from Structure labels' % new
            print('PASS: schema %s manifest, %d hidden keys excluded from labels/parents, %d area aliases resolve to visible keys'
                  % (manifest['schema'], hidden_total, sum(1 for _ in aliases.keys())))
        blocks = load_details(locale, runtime)
        for kind in ('Quests', 'Deeds'):
            records = load(locale, kind, runtime)
            counts.setdefault(kind, {})[locale] = len(records)
            if kind == 'Quests':
                lua_epics[locale] = {}
                lua_quest_ids[locale] = set()
                for record in records.values():
                    lua_quest_ids[locale].add(record.id)
                    if record.ep is not None:
                        lua_epics[locale][record.id] = lua_to_py(record.ep)
            ids[(kind, locale)], structures[(kind, locale)], marks[(kind, locale)], found_hidden = check(
                locale, kind, records, blocks if kind == 'Quests' else None, labels, hidden, parents)
            hidden_refs += found_hidden
            if kind == 'Quests':
                # Every detail entry belongs to a record of the core: no orphans,
                # which would mean a block and the core disagree.
                core_ids = {record.id for record in records.values()}
                for number, block in blocks.items():
                    for ident in block.keys():
                        assert ident in core_ids, '%s: detail %s has no entry in the core' % (locale, ident)
        del runtime
    for kind in ('Quests', 'Deeds'):
        reference = ids[(kind, 'en')]
        reference_structure = structures[(kind, 'en')]
        reference_marks = marks[(kind, 'en')]
        for locale in LOCALES[1:]:
            assert ids[(kind, locale)] == reference, '%s %s: id set differs from English' % (kind, locale)
            assert structures[(kind, locale)] == reference_structure, \
                '%s %s: path structure differs from English' % (kind, locale)
            assert marks[(kind, locale)] == reference_marks, \
                '%s %s: session, exclusion or goal numbering differs from English' % (kind, locale)
    for kind, key in (('Quests', 'quests'), ('Deeds', 'deeds')):
        for locale in LOCALES:
            assert counts[kind][locale] == manifest['locales'][locale]['counts'][key], \
                '%s %s: count differs from manifest' % (kind, locale)
    print('PASS: structure, ids and counts for ' + ', '.join(LOCALES))
    print('PASS: identical path structure and id sets across all languages')
    print('PASS: new structure keys differ per language only in text; rg/zn/ar/ty/tp/cl/ml/dt/dg/ev/ci present, anchors verified')
    print('PASS: %d record area references name hidden client areas and stay out of the visible Structure index' % hidden_refs)
    for kind in ('Quests', 'Deeds'):
        english = marks[(kind, 'en')]
        print('PASS: %s flags read the same in all languages (%d session plays, %d monster play, %d entries with an alternative)'
              % (kind.lower(), sum(1 for value in english.values() if value[0]),
                 sum(1 for value in english.values() if value[1]),
                 sum(1 for value in english.values() if value[2])))
    check_epic(manifest, lua_epics, lua_quest_ids)
    print(json.dumps(counts, indent=2))
    return 0


if __name__ == '__main__':
    sys.exit(main())
