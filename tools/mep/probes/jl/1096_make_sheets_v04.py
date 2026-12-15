"""Jeffrey Lin v0.4 sheet data: copy of sheets_v03.json + Andriy's review 13.12 (finishes with samples, island feed
zone IZ1, HVAC registers Q15 / CT8, 3D per zone, bar niche). Run on the device; writes v0.4_build/sheets_v04.json."""
import json, os, sys
JL = os.path.expanduser('~/mnt/dev/jeffrey-lin-greenleaf') if len(sys.argv) < 2 else sys.argv[1]
src = os.path.join(JL, '01_working/v0.3_build/sheets_v03.json')
dst = os.path.join(JL, '01_working/v0.4_build/sheets_v04.json')
d = json.load(open(src))

# finishes with samples (CL-F-001): code, rgb or texture, where, finish as modelled, status
d['finishes4'] = [
    ['F1', [236, 234, 230], None, 'Base units W wall, bar bases, island (both faces)', 'Fluted (reeded) fronts, off-white; handle channel in F5', 'Name / code / sample: showroom'],
    ['F2', [40, 55, 60], None, 'Tall units 2, 3, 13, 14, top unit 20, full-height panels, filler 1', 'Flat fronts, dark teal', 'Name / code / sample: showroom'],
    ['F3', [236, 235, 235], 'tex/img15_36.png', 'Countertops (W run, bar, island) + waterfall end panels 24, 35, 36', 'White marble look, warm veining', 'Stone, thickness, edge: showroom (2 cm plate assumed)'],
    ['F4', [62, 71, 68], None, 'Bar wall units 25-26', 'Glass doors, smoked; frame finish TBD', 'Lit or not (Q9)', 'red'],
    ['F5', [62, 58, 57], None, 'Carcass, handle channel', 'Graphite', 'Showroom'],
    ['F6', [27, 27, 27], None, 'Plinth, recessed 50 mm (2")', 'Black', 'Showroom'],
    ['SS', [200, 200, 205], None, 'Hood Vent-A-Hood JDH348, refrigerator, dishwasher', 'Stainless (client appliances)', 'Dishwasher: panel or stainless (Q7)', 'red'],
    ['BG', [20, 20, 22], None, 'Wine cooler (island); sinks shown as marks', 'Black glass / dark', 'Models (Q6, Q9)', 'red'],
    ['UX', [193, 193, 193], None, 'Item 16, bar west of the refrigerator', 'Not identified (fluted metal in the model?)', 'Showroom (Q3)', 'red'],
]
d['finish_note'] = ('Colours are screen colours sampled from the showroom model 11/14 - not samples. Finishes are approved on the '
                    'physical samples from the showroom. Codes F1-F6 are marked on the elevations and the 3D views.')

# question register: Q9 with the island feed zone, new Q15 (HVAC)
for q in d['qreg']:
    if q[0] == 'Q9':
        q[2] = ('Wine cooler model (front vent, receptacle I1); bar dishwasher (on A-2.2, not in the list or model)? Glass wall '
                'units lit? Island feed zone IZ1 at the back of island unit 34 (6" deep, all island circuits up through the floor): '
                'unit 34 to keep a service space at the back.')
q15 = ['Q15', 'GC / mechanical', 'HVAC: no mechanical plan in the set (MM-1 = Title 24 measures). Kitchen supply / return registers - floor, toe-kick or wall - '
       'must not land under cabinets or the island. Locate them before rough-in (CT8). A downdraft or toe-kick register in a plinth needs a cut-out by the showroom.', 'OPEN', 'red']
i = next(k for k, q in enumerate(d['qreg']) if q[0] == 'Q14')
d['qreg'].insert(i + 1, q15)

# critical zones: CT8 HVAC
d['ct'].append(['CT8', 'Kitchen floor + plinths, HVAC registers', 'No mechanical plan; raised wood sub-floor (S-1) - ducts usually run below with floor registers',
                'No register under a cabinet or the island; registers at toe-kick only where the showroom cuts the plinth; locate before rough-in (Q15)', 'Before rough-in'])

# RI legend questions (max 6): fold HVAC into the hood row, island feed into Q8 / Q9
for r in d['mepq']:
    if r[0].startswith('Q11'):
        r[0] = 'Q11 / Q15 - Hood, duct, HVAC'
        r[1] = r[1] + ' HVAC: no mechanical plan - locate floor / toe-kick registers before rough-in, none under cabinets (CT8).'
    if r[0].startswith('Q8'):
        r[1] = ('Microwave (countertop KitchenAid) location + receptacle. Island: all circuits up through the floor in zone IZ1 at the back '
                'of unit 34 (raised wood sub-floor, holes clear of joists - verify from the crawl space); I1 wine cooler, I2-I4 in panels, I5 drawer outlet.')
        r[2] = 'I1-I5 IZ1'

d['cl_notes'] = d['cl_notes'][:3] + [
    'Cabinets are drawn as simplified boxes from the showroom model; finishes F1-F6 as on CL-F-001. Renders by the showroom.',
    'Items in red are open questions - see the recommendations sheet.']
d['notes_ri'] = d['notes_ri'] + ['Island: all circuits up through the floor in zone IZ1 (RI-E-101); the kitchen has a raised wood sub-floor (S-1) - holes clear of the joists.']

json.dump(d, open(dst, 'w'), indent=1, ensure_ascii=False)
print('written', dst, 'qreg', [q[0] for q in d['qreg']], 'ct', len(d['ct']), 'finishes4', len(d['finishes4']))
