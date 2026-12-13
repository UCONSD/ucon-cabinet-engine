"""v0.4 after the audit 13.12: counter receptacles from A-3.1 (X6-X9, I6), bar end free (corner 4394), F3 wording,
SS incl. the steam oven, Q15 in the notes, CT9, shorter RI legend rows. Edits sheets_v04.json in place (keeps a copy)."""
import json, os, shutil
JL = os.path.expanduser('~/mnt/dev/jeffrey-lin-greenleaf')
p = os.path.join(JL, '01_working/v0.4_build/sheets_v04.json')
shutil.copy(p, p.replace('.json', '_pre_audit.json'))
d = json.load(open(p))
f = {r[0]: r for r in d['finishes4']}
f['F3'][3] = 'Countertops (W run, bar, island) + end panels 24, 35, 36'
f['F3'][4] = 'White marble look, warm veining; end panels in the model: under the top (overhang 269 N, ~300 E) - waterfall or panel? (Q14)'
f['SS'][3] = 'Hood VAH JDH348, refrigerator, dishwasher, steam oven Miele DGC 7840 AM'
f['UX'][3] = 'Items 16 and 17, bar west of the refrigerator'
d['finish_note'] = ('Colours are screen colours sampled from the showroom model 11/14 - not samples. Finishes are approved on the physical '
                    'samples from the showroom. Codes F1-F6 / SS / UX are marked on the elevations CL-A-201 / 202.')
for q in d['qreg']:
    if q[0] == 'Q10':
        q[2] = ('Receptacles: A-3.1 shows 42" counter receptacles X6-X8 (W counter) and X9 (bar) - kept, GFCI per CEC 210.8 / 210.52(C); '
                'X1-X4 (42") sit behind tall units 2, 3, 14 - delete / move; "REF DED" X5 low (Sub-Zero: top right, E11). Island I2-I4, I6.')
    if q[0] == 'Q4':
        q[2] = q[2] + ' Bar end: free, 209 mm short of the S wall corner (no wall at the east end).' if 'Bar end' not in q[2] else q[2]
for r in d['recs']:
    if r[0] == 'R6':
        r[1] = 'A-3.1 42" receptacles X1-X4 behind tall units; counter receptacles X6-X9 kept'
        r[2] = 'architect / electrician: delete / move X1-X4, GFCI on the counter receptacles (Q10)'
d['mepq'] = [
    ['Q2 CRITICAL - Refrigerator (FC-A1)', 'Sub-Zero CL3650UFD/S: opening 35 1/2" x 83 3/4" x 24"; receptacle E11 top right (75 1/2"-82 1/2"); X5 low - move.', 'E11 P5 X5'],
    ['Q6 CRITICAL - Sink 6 (FC-M4 / M7)', 'Sink model + width (36" does not fit the 900 base), drawer U-cut-out. Drain arm window 21 1/2"-22" (9" bowl).', 'P2-P4'],
    ['Q11 / Q15 - Hood, duct, HVAC', 'Hood CFM (VAH); > 400 cfm make-up air. Bottom 22 3/4" over the counter. HVAC registers: locate, none under cabinets (CT8).', 'E4 M1'],
    ['Q10 - Receptacles + GFCI', 'Counter X6-X9 kept, GFCI; X1-X4 behind tall units: delete / move.', 'X1-X9'],
    ['Q8 / Q9 - Microwave, island', 'Microwave location. Island circuits up in IZ1 (back of unit 34, clear of joists); I1 wine cooler, I2-I4 / I6 panels, I5 drawer.', 'I1-I6 IZ1'],
    ['Q12 - Blocking + anchoring', 'B1 2x6 for wall units 25-26 before drywall; tall units 2, 3, 13, 14 anchoring; hood blocking; LED if lit.', 'B1 E13 S1 LV']]
if not any(r[0] == 'CT9' for r in d['ct']):
    d['ct'].append(['CT9', 'W wall behind tall units 2, 3, 13, 14', 'Full-height units, scribed to the wall', 'Wall flat and plumb 1/8" in 8 ft behind the tall units', 'S1 + S2'])
d['notes_in'] = [n.replace('(Q1-Q14)', '(Q1-Q15)') for n in d['notes_in']]
json.dump(d, open(p, 'w'), indent=1, ensure_ascii=False)
print('ok', [q[0] for q in d['qreg']][-5:], len(d['ct']))
