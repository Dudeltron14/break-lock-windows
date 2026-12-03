"""Original low-poly race aircraft. Run with Blender: blender -b --python build_planes.py"""
import bpy
import math
from pathlib import Path
from mathutils import Vector

OUT = Path(__file__).resolve().parent
# Source dimensions halved; (span X, height Y, length Z) in metres.
SIZES = {'trainer': (5.50, 1.36, 4.14),
         'swept': (5.65, 2.235, 5.715),
         'delta': (4.55, 2.60, 7.15),
         'interceptor': (5.80, 1.88, 7.40)}

# Author in Godot coordinates; Blender's native axes are X, -Z, Y.
def b(p):
    x, y, z = p
    return (x, -z, y)


def mat(name, rgb, metallic=0):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get('Principled BSDF')
    bsdf.inputs['Base Color'].default_value = (*rgb, 1)
    bsdf.inputs['Metallic'].default_value = metallic
    bsdf.inputs['Roughness'].default_value = .56
    return m


def mesh(name, verts, faces, material):
    me = bpy.data.meshes.new(name)
    me.from_pydata([b(v) for v in verts], [], faces)
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    ob.data.materials.append(material)
    # Correct winding for arbitrary authored polygons.
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return ob


def plate(name, outline, y, thick, material):
    n = len(outline)
    v = [(x, y + thick/2, z) for x, z in outline] + [(x, y - thick/2, z) for x, z in outline]
    f = [tuple(range(n)), tuple(range(2*n-1, n-1, -1))]
    f += [(i, (i+1)%n, (i+1)%n+n, i+n) for i in range(n)]
    return mesh(name, v, f, material)


def body(name, rings, material, sides=8):
    # Each ring: (Z, lateral radius, vertical radius, center Y).
    v = [(rx*math.cos(2*math.pi*i/sides), cy+ry*math.sin(2*math.pi*i/sides), z)
         for z, rx, ry, cy in rings for i in range(sides)]
    f = [tuple(range(sides-1, -1, -1))]
    f += [(r*sides+i, r*sides+(i+1)%sides, (r+1)*sides+(i+1)%sides, (r+1)*sides+i)
          for r in range(len(rings)-1) for i in range(sides)]
    f.append(tuple((len(rings)-1)*sides+i for i in range(sides)))
    return mesh(name, v, f, material)


def fin(name, outline, thick, material):
    n = len(outline)
    v = [(thick/2, y, z) for y,z in outline] + [(-thick/2,y,z) for y,z in outline]
    f = [tuple(range(n)), tuple(range(2*n-1,n-1,-1))]
    f += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    return mesh(name, v, f, material)


def select_export(filename):
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=str(OUT / (filename+'.glb')), export_format='GLB',
                              use_selection=True, export_yup=True, export_apply=True)
    print('EXPORTED', filename+'.glb', (OUT/(filename+'.glb')).stat().st_size, 'bytes')


def clear():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)


def build_trainer():
    clear()
    S,H,L = SIZES['trainer']; a=S/2; nose=-L/2; tail=L/2
    cream=mat('Ivory enamel',(.82,.88,.78)); blue=mat('Deep blue stripe',(.065,.18,.30))
    glass=mat('Teal tinted canopy',(.055,.27,.33),.2); dark=mat('Carbon propeller',(.045,.055,.06))
    body('Four-seat box fuselage',[(nose,.07,.12,.08),(-1.65,.35,.31,.08),(.25,.40,.33,.08),(1.25,.26,.25,.05),(tail,.11,.13,.04)],cream)
    # Straight constant-chord high wing with subtly rounded/tapered tip.
    for side in (-1,1):
        plate('High straight wing',[(0,-.76),(side*2.49,-.76),(side*a,-.66),(side*a,.12),(side*2.49,.24),(0,.33)],.42,.10,cream)
        plate('Blue wingtip',[(side*2.50,-.72),(side*a,-.66),(side*a,.12),(side*2.50,.21)],.425,.105,blue)
        plate('Tailplane',[(0,1.32),(side*.94,1.39),(side*1.0,1.88),(0,1.81)],.15,.07,cream)
        # Fixed gear and wheels, deliberately simple silhouette.
        mesh('Landing strut',[(side*.46,-.12,.48),(side*.50,-.48,.48),(side*.54,-.48,.48)],[(0,1,2)],dark)
        bpy.ops.mesh.primitive_cube_add(size=1, location=b((side*.56,-.50,.48)))
        wheel=bpy.context.object; wheel.name='Fixed wheel'; wheel.dimensions=(.19,.20,.13); bpy.ops.object.transform_apply(location=False,rotation=False,scale=True); wheel.data.materials.append(dark)
    fin('Trainer vertical tail',[(.08,1.33),(.08,1.96),(.795,1.83),(.74,1.43)],.09,blue)
    plate('Nose propeller', [(-.74,nose),(.74,nose),(.74,nose+.035),(-.74,nose+.035)],.08,.045,dark)
    body('Cabin glazing',[(-1.36,.27,.08,.36),(-1.12,.32,.18,.37),(-.18,.35,.19,.37),(.16,.31,.07,.37)],glass,8)
    select_export('trainer')


def build_swept():
    clear()
    S,H,L=SIZES['swept']; a=S/2; nose=-L/2; tail=L/2
    silver=mat('Satin aluminum',(.50,.60,.63),.45); navy=mat('Navy accent',(.04,.11,.19))
    glass=mat('Amber canopy',(.15,.36,.37),.22); jet=mat('Dark intake',(.045,.065,.09))
    body('Swept jet fuselage',[(nose,.045,.06,-.02),(-2.17,.27,.26,-.03),(-1.1,.42,.40,-.04),(.4,.45,.43,-.05),(1.8,.30,.31,-.06),(tail,.24,.25,-.06)],silver)
    for side in (-1,1):
        # Root leading edge forward of heavily swept tip leading edge.
        plate('Swept wing',[(0,-1.10),(side*.55,-1.10),(side*a,.22),(side*a,.62),(side*.75,1.07),(0,1.08)],-.16,.085,silver)
        plate('Swept horizontal stabilizer',[(0,1.62),(side*.37,1.67),(side*1.20,2.27),(side*1.19,2.55),(0,2.37)],.04,.065,navy)
        plate('Accent tip',[(side*(a-.13),.22),(side*a,.22),(side*a,.62),(side*(a-.13),.67)],-.15,.09,navy)
    fin('Tall swept rudder',[( -.30,1.42),(-.34,2.41),(1.755,2.69),(1.755,2.36)],.12,navy)
    body('Bubble canopy',[(-1.66,.13,.06,.39),(-1.17,.30,.21,.46),(-.42,.31,.20,.47),(-.08,.23,.06,.43)],glass)
    body('Jet exhaust lip',[(tail-.02,.245,.24,-.06),(tail,.22,.21,-.06)],jet)
    select_export('swept')


def build_delta():
    clear()
    S,H,L=SIZES['delta']; a=S/2; nose=-L/2; tail=L/2
    red=mat('Burnt coral enamel',(.63,.18,.14)); white=mat('Sand accent',(.89,.76,.56))
    glass=mat('Smoke canopy',(.06,.13,.21),.20); exhaust=mat('Graphite exhaust',(.04,.05,.06))
    body('Needle-nose delta fuselage',[(nose,.025,.035,-.04),(-2.78,.20,.19,-.04),(-1.35,.41,.37,-.05),(.7,.47,.40,-.08),(2.34,.39,.35,-.08),(tail,.30,.28,-.08)],red)
    for side in (-1,1):
        # Broad triangular planform and short swept trailing edge; no horizontal tail.
        plate('Delta wing',[(0,-1.55),(side*.47,-1.28),(side*a,1.08),(side*a,1.40),(side*.76,2.31),(0,2.41)],-.16,.075,red)
        plate('Sand delta tip',[(side*(a-.18),.89),(side*a,1.08),(side*a,1.40),(side*(a-.18),1.63)],-.15,.08,white)
    fin('Delta upright',[( -.44,1.75),(-.44,2.76),(2.13,3.24),(2.13,2.42)],.11,white)
    body('Tandem canopy',[(-2.19,.12,.04,.34),(-1.75,.26,.18,.38),(-.90,.29,.19,.39),(-.48,.23,.05,.36)],glass)
    body('Round exhaust',[(3.54,.30,.27,-.08),(tail,.25,.23,-.08)],exhaust)
    select_export('delta')


def build_interceptor():
    clear()
    S, H, L = SIZES['interceptor']; a = S / 2; nose = -L / 2; tail = L / 2
    grey = mat('Tactical stealth grey', (.22, .24, .27), .40)
    dark = mat('Carbon chine facet', (.08, .09, .11), .20)
    cyan = mat('Tactical cyan accent', (.08, .72, .85), .15)
    glass = mat('Gold electro canopy', (.16, .28, .30), .30)
    exhaust = mat('Titanium nozzle', (.15, .15, .16), .78)

    # Chined fuselage body (8-sided diamond/hexagonal rings)
    body('Interceptor chined fuselage', [
        (nose, .02, .02, -.05),
        (-3.00, .18, .10, -.04),
        (-2.10, .36, .17, -.03),
        (-1.40, .43, .21, -.03),
        ( 0.00, .45, .23, -.03),
        ( 1.20, .45, .22, -.03),
        ( 1.95, .44, .20, -.03),
        ( 2.85, .40, .18, -.04),
        ( 3.42, .38, .15, -.05),
    ], grey, sides=8)

    for side in (-1, 1):
        plate('Caret intake cheek', [
            (side * .43, -1.40),
            (side * .73, -1.30),
            (side * .73,  1.80),
            (side * .44,  1.80)
        ], -.15, .25, grey)
        plate('Intake entrance dark', [
            (side * .43, -1.40),
            (side * .73, -1.30),
            (side * .68, -1.25),
            (side * .43, -1.35)
        ], -.15, .24, dark)

        plate('Swept trapezoidal wing', [
            (0, -.97),
            (side * .43, -.97),
            (side * a, .70),
            (side * (a - .16), 1.28),
            (side * .44, 1.01),
            (0, 1.01)
        ], -.04, .08, grey)
        plate('Wingtip accent', [
            (side * (a - .16), .70),
            (side * a, .70),
            (side * (a - .16), 1.28),
            (side * (a - .32), 1.28)
        ], -.04, .085, cyan)
        plate('Horizontal taileron', [
            (side * .38, 2.15),
            (side * 1.50, 3.20),
            (side * 1.35, 3.55),
            (side * .38, 3.35)
        ], -.04, .05, grey)

        fin_v = [
            (side * .50, .15, 1.95), (side * .44, .15, 3.42),
            (side * .82, 1.605, 3.38), (side * .90, 1.605, 2.55),
            (side * (.50 - side * .035), .15, 1.95), (side * (.44 - side * .035), .15, 3.42),
            (side * (.82 - side * .035), 1.605, 3.38), (side * (.90 - side * .035), 1.605, 2.55)
        ]
        fin_f = [
            (0, 1, 2, 3), (7, 6, 5, 4),
            (0, 3, 7, 4), (1, 0, 4, 5), (2, 1, 5, 6), (3, 2, 6, 7)
        ]
        mesh('Canted vertical fin', fin_v, fin_f, grey)

    for cx in (-.23, .23):
        body('Twin nozzle', [
            (3.42, .19, .19, -.05),
            (tail, .14, .14, -.05)
        ], exhaust, sides=8)

    body('Canopy glass', [
        (-2.25, .10, .08, .18),
        (-1.75, .22, .24, .24),
        (-1.20, .24, .28, .24),
        (-.65, .18, .14, .20)
    ], glass, sides=8)

    select_export('interceptor')


def verify():
    for name, (span,height,length) in SIZES.items():
        clear()
        path=OUT/(name+'.glb')
        bpy.ops.import_scene.gltf(filepath=str(path))
        objects=[o for o in bpy.context.scene.objects if o.type=='MESH']
        assert objects, f'{name}: no meshes'
        verts=[o.matrix_world @ Vector(corner) for o in objects for corner in o.bound_box]
        # Blender X/Y/Z => Godot X/-Z/Y, after glTF importer axis conversion.
        mins=[min(v[i] for v in verts) for i in range(3)]
        maxs=[max(v[i] for v in verts) for i in range(3)]
        actual=(maxs[0]-mins[0],maxs[2]-mins[2],maxs[1]-mins[1])
        assert abs(actual[0]-span)<.03 and abs(actual[2]-length)<.03, (name, actual)
        assert abs(actual[1]-height)<.03, (name, actual)
        # This is the farthest-forward point in the imported geometry.
        assert abs(maxs[1] - length/2)<.03, (name, mins,maxs)
        tris=sum(len(p.vertices)-2 for o in objects for p in o.data.polygons)
        assert tris < 500, (name,tris)
        print('VERIFIED',name, 'bounds X/height/depth:',tuple(round(v,3) for v in actual),
              'mesh_objects:',len(objects),'triangles:',tris,'nose Godot Z:',round(-maxs[1],3))


if __name__=='__main__':
    build_trainer(); build_swept(); build_delta(); build_interceptor(); verify()
