# LA final check rows (26 plan rows + 8 heights) from compare.json; writes rows.json and rows.rb (CHECK_ROWS for the LayOut CHECK sheet).
# Manual decisions for rows the script could not resolve are hard-coded below (LA only).
import json
A=lambda s:s
rows=[
# no, dim, arch mm, model mm, from -> to, result
("1","10'-6\"",3200.4,3200.4,"facade inner stud 6165.0 -> CL window N nook 9365.4","OK"),
("2","2'-9\"",838.2,838.2,"CL window N nook -> nook E wall outer stud 10203.6","OK"),
("3","7'-4 3/4\"",2254.2,2254.3,"fireplace bay W stud 2320.0 -> bay E outer stud 4574.3","OK"),
("4","5'-8 1/8\"",1730.4,1730.4,"bay E outer stud -> facade outer stud 6304.7","OK"),
("5","18'-7 3/8\"",5673.7,5673.8,"garage S wall end (stud) 630.9 -> facade outer stud","OK"),
("6","2'-7 1/2\"",800.1,799.2,"garage wall stud -168.3 -> garage S wall end (stud) 630.9","OK"),
("7","5'-7\"",1701.8,1701.8,"great room W wall inner stud 618.2 -> bay W stud 2320.0","OK"),
("8","6'-2 3/8\"",1889.1,1889.1,"facade outer stud -> CL door L nook 8193.8","OK"),
("9","6'-1 5/8\"",1870.1,1870.1,"CL door L nook -> nook E wall inner stud 10063.9","OK"),
("10","35'-9 5/8\"",10912.5,10913.4,"N wall outer stud +155.6 -> S wall outer stud -10757.8","OK"),
("11","2'-6 7/8\"",784.2,784.2,"N wall outer stud -> oven niche stub end (stud) -628.6","OK"),
("12","5'-5 1/8\"",1654.2,1654.2,"stub end -> facade pier end -2282.8 (opening to nook)","OK"),
("13","2'-11 7/8\"",911.2,911.2,"pier end -> nook S wall inner stud -3194.0","OK"),
("14","8'-2 7/8\"",2511.4,2511.4,"CL window E nook -682.6 -> nook S wall inner stud","OK"),
("15","6'-3 5/8\"",1920.9,1920.9,"nook S wall inner stud -> CL door L dining -5114.9","OK"),
("16","5'-8\" + 2'-3\"",2413.0,2413.0,"CL door L dining -> CL window 1 -7527.9 (middle tick: facade trim, not modelled)","OK"),
("17","8'-3\"",2514.6,2514.6,"CL window 1 -> CL window 2 -10042.5","OK"),
("18","4'-10 3/4\"",1489.0,1489.0,"N wall outer stud -> CL door B -1333.4","OK"),
("19","4'-1 3/4\"",1263.6,1263.7,"garage S wall stud -5765.7 -> hall wall stud -7029.4 (hall opening)","OK"),
("20","1'-5 1/8\"",435.0,435.0,"bay back outer stud -11192.8 -> S wall outer stud","OK"),
("21","door K chain from S",None,None,"CL door K: chain from S wall -9700.5, chain from N (model) -9695.9","DELTA 4.6 - drawing chains disagree"),
("22","17'-6 1/8\"",5337.0,None,"garage wall stud -> oven niche W wall","REMOVED (shell v0.13)"),
("23","3'-3 1/4\"",996.3,None,"oven niche W wall -> facade inner stud","REMOVED (shell v0.13)"),
("24","1'-11\"",584.2,None,"CL door B -> fridge niche wall N","REMOVED (shell v0.13)"),
("25","3'-8\"",1117.6,None,"fridge niche wall N -> wall S","REMOVED (shell v0.13)"),
("26","8'-11 1/2\"",2730.5,None,"fridge niche wall S -> garage S wall stud","REMOVED (shell v0.13)"),
]
heights=[
("H1","ceiling 8'-11 3/4\"",2736.9,2737.0,"A-3.02 section 1","OK"),
("H2","window #2 sill 3'-2\"",965.2,965.0,"A-4.00 E / A-4.02 N, vectors","OK"),
("H3","window #2 head 8'-2\"",2489.2,2489.0,"A-4.00 E / A-4.02 N, vectors","OK"),
("H4","door L head 8'-9\"",2667.0,2667.0,"A-8.01; A-3.02 vector 2665","OK"),
("H5","door B head 7'-0\"",2133.6,2133.6,"A-8.01; A-3.01 vector 2131.6","OK"),
("H6","door K head 6'-10\"",2082.8,2082.8,"A-8.01 only (no view)","OK - schedule only"),
("H7","header over nook opening",None,2667.0,"no drawing","ASSUMED"),
("H8","hall opening head",2737.0,2737.0,"A-3.02: full height","OK"),
]
json.dump(dict(rows=rows,heights=heights),open('rows.json','w'),indent=1)
def f(v): return '' if v is None else ('%.1f'%v)
def dl(a,m): return '' if (a is None or m is None) else '%+.1f'%(m-a)
lines=[]
for r in rows+heights:
    lines.append([r[0],r[1],f(r[2]),f(r[3]),dl(r[2],r[3]),r[4],r[5]])
print(len(rows),len(heights))
open('rows.rb','w').write('CHECK_ROWS = '+json.dumps(lines,ensure_ascii=False)+'.freeze\n')
