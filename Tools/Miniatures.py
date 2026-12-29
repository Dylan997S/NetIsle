"""Build all artwork from primitives in Blender 5.3. Run from the project root."""
import bpy as b, math as m, os, sys, json
from mathutils import Vector
from math import pi
scene=b.context.scene
scene.render.engine='CYCLES'
scene.cycles.samples=32
scene.cycles.max_bounces=5
scene.cycles.use_denoising=True
scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG'
scene.render.film_transparent=True
scene.view_settings.view_transform='AgX'
scene.view_settings.look='AgX - Medium High Contrast'
scene.world.use_nodes=True
scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.38,.45,.62,1)
scene.world.node_tree.nodes['Background'].inputs[1].default_value=.6
assets=os.path.abspath('App/Assets.xcassets')
def rgb(c):
    return tuple((int(c[i:i+2],16)/255)**2.2 for i in [0,2,4])+(1,)
def mat(c,r=.38,metal=.12,glow=0):
    a=b.data.materials.new(c)
    a.use_nodes=True
    bs=a.node_tree.nodes['Principled BSDF']
    bs.inputs['Base Color'].default_value=rgb(c)
    bs.inputs['Metallic'].default_value=metal
    bs.inputs['Roughness'].default_value=r
    if glow:
        bs.inputs['Emission Color'].default_value=rgb(c)
        bs.inputs['Emission Strength'].default_value=glow
    return a
ice=mat('D8E7F0',.29,.57)
white=mat('F6FAFF',.22)
dark=mat('263041',.34,.4)
black=mat('090D19')
steel=mat('647087',.32,.75)
gray=mat('A2B4C9',.3,.79)
glass=mat('101D2C',.13,.53)
mint=mat('26FFBC',.2,.2,3)
blue=mat('3DA3FF',.3,.2,3)
violet=mat('914AFF',.24,.1,2)
amber=mat('FF8330',.3,.2,2)
silver=mat('D7D9E4',.27,.84)
def finish(obj,a,bevel=0):
    obj.data.materials.append(a)
    if bevel:
        mod=obj.modifiers.new('edge','BEVEL')
        mod.width=bevel;mod.segments=6
        mod.harden_normals=True
        obj.modifiers.new('weights','WEIGHTED_NORMAL')
    return obj
def box(p,d,a,bevel=.02,rot=(0,0,0)):
    b.ops.mesh.primitive_cube_add(size=1,location=p)
    ob=b.context.object; ob.dimensions=d
    b.ops.object.transform_apply(location=False,rotation=False,scale=True)
    ob.rotation_euler=rot
    return finish(ob,a,bevel)
def cyl(p,r,h,a,axis='z',bevel=.008):
    rot={'z':(0,0,0),'x':(0,pi/2,0),'y':(pi/2,0,0)}[axis]
    b.ops.mesh.primitive_cylinder_add(vertices=64,radius=r,depth=h,location=p,rotation=rot)
    return finish(b.context.object,a,bevel)
def ring(p,r,w,a,axis='y'):
    rot={'z':(0,0,0),'x':(0,pi/2,0),'y':(pi/2,0,0)}[axis]
    b.ops.mesh.primitive_torus_add(major_radius=r,minor_radius=w,major_segments=72,minor_segments=14,location=p,rotation=rot)
    return finish(b.context.object,a)
def plate(x,y,z,w,d,h,r,a):
    verts=[]
    for i,(sx,sy) in enumerate([(1,1),(-1,1),(-1,-1),(1,-1)]):
        for j in range(13):
            ang=(i+j/12)*pi/2
            verts.append((x+(w/2-r)*sx+r*m.cos(ang),y+(d/2-r)*sy+r*m.sin(ang),z-h/2))
    n=len(verts)
    verts+=[(x0,y0,z0+h) for x0,y0,z0 in verts]
    faces=[tuple(reversed(range(n))),tuple(range(n,n*2))]+[(i,(i+1)%n,n+(i+1)%n,n+i) for i in range(n)]
    mesh=b.data.meshes.new('shell');mesh.from_pydata(verts,[],faces);mesh.update()
    o=b.data.objects.new('shell',mesh);b.context.collection.objects.link(o);finish(o,a,min(h/7,.026))
def vents(x,y,z,n,dist,l,h=.025):
    for j in range(n):box((x,y+dist*(j-(n-1)/2),z),(.012,h,l),black,.004)
def stripe(x,y,z,w,a,h=.035):box((x,y,z),(w,.022,h),a,h/2)
def nas():
    plate(0,0,.08,2.3,2.02,.16,.12,black)
    box((0,0,.98),(2.54,2.22,1.81),ice,.135)
    box((0,-1.08,.96),(2.41,.15,1.68),dark,.074)
    for k in range(4):
        x=-.902+k*.507
        box((x,-1.17,.96),(.484,.12,1.56),black,.047)
        box((x,-1.245,.99),(.414,.055,1.41),steel,.035)
        box((x,-1.281,1),(.33,.033,1.32),dark,.016)
        stripe(x,-1.31,1.54,.158,mint)
        cyl((x,-1.308,.5),.055,.03,black,'y')
        stripe(x,-1.331,.5,.072,gray,.012)
    for j in range(5):cyl((1.009,-1.16,1.6-j*.126),.027,.03,[mint,blue][j==0],'y')
    cyl((1.009,-1.16,.45),.097,.035,steel,'y');ring((1.009,-1.19,.45),.061,.009,blue)
    vents(1.268,.21,.87,15,.085,.62,.035)
def server():
    for k in range(3):
        z=k*.54+.285
        box((0,0,z),(2.98,1.95,.515),[steel,gray,ice][k],.08)
        box((0,-.985,z),(2.87,.095,.41),dark,.044)
        for j in range(6):
            x=-1.16+j*.394
            box((x,-1.049,z),(.362,.06,.32),black,.03)
            for n in range(3):stripe(x,-1.086,z-.104+n*.056,.28,steel,.022)
            stripe(x-.08,-1.086,z+.09,.084,mint if j or k else amber)
        for j in range(2):cyl((1.21,-1.045,z+.074-j*.148),.048,.04,[mint,blue][j],'y')
        vents(1.49,.27,z,14,.065,.21)
def router():
    plate(0,0,.12,2.61,1.69,.21,.32,black)
    plate(0,0,.25,2.78,1.84,.11,.31,mint)
    plate(0,0,.52,2.84,1.9,.49,.33,white)
    stripe(0,-.955,.49,1.26,glass,.13)
    for i in range(6):stripe(-.46+i*.185,-.97,.49,.072,mint if i<5 else blue,.037)
    for i,x in enumerate([-1.15,-.42,.42,1.15]):
        ang=[-.225,0,0,.225][i]
        cyl((x,.66,.8),.112,.13,dark)
        box((x+.666*m.sin(ang),.66,.87+.666*m.cos(ang)),(.169,.152,1.35),ice,.068,(0,ang,0))
    for i in range(4):ring((0,-.12,.764),.108+i*.079,.009,gray,'z')
    cyl((0,-.12,.772),.066,.014,steel)
    for i in range(10):box((1.42,-.48+i*.1,.51),(.018,.047,.16),steel,.007)
def mac():
    cyl((0,0,.078),1.015,.15,black)
    plate(0,0,.47,2.56,2.56,.78,.47,silver)
    for x in [-.74,-.43]:
        stripe(x,-1.288,.45,.197,black,.076)
    cyl((.52,-1.28,.45),.072,.034,black,'y')
    cyl((.85,-1.28,.45),.03,.034,mint,'y')
    for i in range(3):
        box((-.15+i*.15,0,.864),(.083,[.27,.5,.35][i],.01),steel,.005)
def tower():
    box((0,0,.11),(1.35,2.12,.22),black,.07)
    box((0,0,1.58),(1.63,2.47,2.83),dark,.085)
    box((.813,0,1.71),(.045,2.23,2.25),glass,.04)
    for j in range(2):
        box((.855,.48-j*.25,2.27),(.05,.115,.77),violet,.029)
    cyl((.85,-.44,2.23),.42,.06,steel,'x')
    ring((.9,-.44,2.23),.34,.046,blue,'x')
    cyl((.91,-.44,2.23),.235,.04,dark,'x')
    for j in range(2):
        box((.86,0,1.36-.404*j),(.12,1.93,.35),steel,.05)
        box((.927,0,1.36-.404*j),(.02,1.77,.22),black,.03)
        box((.945,-.46,1.36-.404*j),(.02,.625,.038),mint,.016)
    box((0,-1.234,1.61),(1.442,.102,2.654),glass,.051)
    for j in range(3):
        z=2.45-.834*j
        cyl((0,-1.29,z),.402,.044,black,'y')
        ring((0,-1.331,z),.356,.039,[mint,blue,violet][j])
        for k in range(9):
            t=k*pi*2/9
            box((.215*m.sin(t),-1.323,z+.215*m.cos(t)),(.11,.027,.221),steel,.02,(0,t+.34,0))
        cyl((0,-1.34,z),.133,.042,dark,'y')
    for i in range(17):box((0,-.6+i*.081,2.996),(1.18,.038,.01),black,.008)
def screen(z,w,h,y,frame):
    box((0,y,z),(w,.137,h),frame,.067)
    box((0,y-.072,z),(w-.084,.049,h-.084),black,.024)
    a=mat('17244B',.26,.15)
    nodes=a.node_tree.nodes;links=a.node_tree.links
    coords=nodes.new('ShaderNodeTexCoord')
    noise=nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value=1.4
    noise.inputs['Detail'].default_value=1
    ramp=nodes.new('ShaderNodeValToRGB').color_ramp
    ramp.elements[0].position=.22;ramp.elements[0].color=rgb('041932')
    ramp.elements[1].position=.75;ramp.elements[1].color=rgb('B2FFF3')
    for p,c in [(.32,'163A89'),(.46,'9051ED'),(.48,'483ECE'),(.57,'173790'),(.61,'2074EB'),(.71,'46FFD8')]:
        ramp.elements.new(p).color=rgb(c)
    links.new(coords.outputs['Generated'],noise.inputs[0])
    links.new(noise.outputs['Fac'],nodes['Color Ramp'].inputs[0])
    links.new(nodes['Color Ramp'].outputs[0],nodes['Principled BSDF'].inputs['Emission Color'])
    nodes['Principled BSDF'].inputs['Emission Strength'].default_value=1.5
    box((0,y-.103,z),(w-.19,.02,h-.202),a,.01)
def monitor():
    plate(0,0,.048,1.12,.89,.09,.1,silver)
    box((0,.1,.53),(.46,.176,.94),silver,.04)
    screen(1.47,3.18,1.982,0,ice)
def laptop():
    plate(0,0,.068,2.76,1.84,.135,.126,silver)
    screen(1.022,2.739,1.79,.847,silver)
    plate(0,-.523,.14,.89,.56,.02,.04,gray)
    for i in range(5):
        for j in range(13):box((-.99+j*.166,.581-i*.163,.152),(.146,.145,.03),dark,.014)
def hub():
    plate(0,0,.13,2.8,1.604,.21,.17,steel)
    plate(0,0,.36,2.92,1.71,.4,.183,ice)
    for i in range(8):
        x=-1.028+i*.294
        stripe(x,-.86,.338,.237,black,.204)
        stripe(x,-.878,.436,.094,mint,.026)
    vents(1.46,.02,.345,11,.09,.18)
def other():
    plate(0,0,.176,1.59,1.59,.33,.51,dark)
    plate(0,0,1.06,1.86,1.86,1.81,.6,ice)
    cyl((0,0,1.96),.61,.03,glass);ring((0,0,1.99),.5,.03,mint,'z')
    stripe(0,-.938,1.145,.412,black,.124)
    stripe(0,-.958,1.145,.179,mint,.046)
def light(pos,power,size,col,target):
    b.ops.object.light_add(type='AREA',location=pos)
    l=b.context.object;l.data.energy=power;l.data.shape='DISK';l.data.size=size;l.data.color=col
    l.rotation_euler=(Vector(target)-l.location).to_track_quat('-Z','Y').to_euler()
def setup(center,scale=4,cam=(5.8,-9,5.1)):
    b.ops.object.camera_add(location=Vector(center)+Vector(cam))
    c=b.context.object
    c.rotation_euler=(Vector(center)-c.location).to_track_quat('-Z','Y').to_euler()
    c.data.type='ORTHO';c.data.ortho_scale=scale
    scene.camera=c
    light((-4,-4,6),540,5,(.9,.96,1),center)
    light((4,4,4.1),830,3,(.32,.58,1),center)
    light((1,-5,2.7),123,3,(.89,1,1),center)
    light((-3,3,3),490,3,(.25,1,.85),center)
    light((4,-1,2),139,4,(.83,.82,1),center)
    return c
def clear():
    b.ops.object.select_all(action='SELECT');b.ops.object.delete()
def output(name,sz=640,icon=False):
    folder=assets+'/'+name+('.appiconset' if icon else '.imageset')
    os.makedirs(folder,exist_ok=True)
    desc={'filename':name+'.png','idiom':'universal'}
    desc.update({'size':'1024x1024','platform':'ios'} if icon else {'scale':'1x'})
    json.dump({'images':[desc],'info':{'author':'xcode','version':1}},open(folder+'/Contents.json','w'))
    scene.render.resolution_x=scene.render.resolution_y=sz
    scene.render.filepath=folder+'/'+name+'.png'
    b.ops.render.render(write_still=True)
def icon():
    clear()
    box((0,0,-.56),(40,40,.5),mat('071221',.5,0))
    plate(0,0,-.13,2.88,2.88,.25,.56,mat('2454BE',.33,.36))
    plate(0,0,.13,2.7,2.7,.14,.5,mat('29A8FE',.26,.4,1))
    plate(0,0,.365,2.81,2.81,.27,.56,mat('103148',.29,.5))
    plate(0,0,.583,2.57,2.57,.14,.48,mat('27FFC4',.26,.36,1.5))
    plate(0,0,.777,2.7,2.7,.24,.54,mat('30CFB1',.25,.44))
    plate(0,0,.868,2.64,2.64,.11,.52,mat('122D3A',.22,.4))
    for i in range(3):
        plate(-.51+i*.51,0,.985,.287,[.844,1.644,1.177][i],.134,.14,mat('AAFFEB',.23,.1,1.4))
    setup((0,0,.37),4.315,(6,-7,10))
    scene.render.film_transparent=False;scene.render.image_settings.color_mode='RGB'
    output('AppIcon',1024,True)
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
for fn in [router,nas,server,tower,mac,monitor,laptop,hub,other]:
    if args and fn.__name__ not in args: continue
    clear();fn()
    points=[o.matrix_world@Vector(p) for o in scene.objects if o.type=='MESH' for p in o.bound_box]
    c=setup((0,0,1))
    b.context.view_layer.update()
    projected=[c.matrix_world.inverted()@p for p in points]
    bounds=[(min(p[i] for p in projected),max(p[i] for p in projected)) for i in (0,1)]
    c.location+=c.matrix_world.to_quaternion() @ Vector((sum(bounds[0])/2,sum(bounds[1])/2,0))
    c.data.ortho_scale=max(h-l for l,h in bounds)*1.065
    output(fn.__name__)
if not args or 'icon' in args: icon()
