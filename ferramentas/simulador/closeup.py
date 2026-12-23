# closeup.py entrada.json saida.json escala : aproxima a camera na heroina
import json,sys,math
fr=json.load(open(sys.argv[1])); h=float(sys.argv[3])
for f in fr:
    # a heroina: pecas com contorno em z perto de 1.5
    xs=[p['c'][0] for p in f['parts'] if p.get('o') and 0.2<p['c'][2]<2.8 and p['s'][1]<3]; ys=[p['c'][1] for p in f['parts'] if p.get('o') and 0.2<p['c'][2]<2.8]
    xs.sort(); ys.sort(); x=xs[len(xs)//2]; y=max(3.2,ys[len(ys)//2]-.6)
    f['fov']=8; f['cam'][0]=x; f['cam'][1]=y; f['cam'][2]=h/2/math.tan(math.radians(4)); f['gui']={"kids":[]}
json.dump(fr,open(sys.argv[2],'w'))
