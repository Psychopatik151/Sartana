import bpy,numpy as np
def obj(name,V,t):
    m=bpy.data.meshes.new(name);m.from_pydata(V.tolist(),[],t.tolist());o=bpy.data.objects.new(name,m);bpy.context.scene.collection.objects.link(o);return o
def sim(V,t,pin,colliders,frames=45,grow=.05,bend=.6,tension=15,dist=.004,selfc=False,start=None,gravity=-9.8):
    bpy.ops.wm.read_factory_settings(use_empty=True);S=bpy.context.scene;S.gravity=(0,gravity,0);S.frame_end=frames
    for i,(CV,ct) in enumerate(colliders):
        c=obj('c%d'%i,CV,ct);c.modifiers.new('col','COLLISION');c.collision.thickness_outer=dist;c.collision.cloth_friction=8;c.collision.use_culling=False
    o=obj('cloth',V,t);g=o.vertex_groups.new(name='pin')
    for i in np.nonzero(pin>0)[0]:g.add([int(i)],float(pin[i]),'REPLACE')
    m=o.modifiers.new('cl','CLOTH');s=m.settings;s.quality=6;s.mass=.25;s.tension_stiffness=s.compression_stiffness=tension;s.shear_stiffness=5;s.bending_stiffness=bend
    s.tension_damping=s.compression_damping=10;s.air_damping=3;s.vertex_group_mass='pin';s.pin_stiffness=1;s.shrink_min=-grow;s.shrink_max=-grow
    k=m.collision_settings;k.distance_min=dist;k.collision_quality=2;k.use_self_collision=selfc;k.self_distance_min=.003
    m.point_cache.frame_end=frames
    for f in range(1,frames+1):S.frame_set(f)
    d=bpy.context.evaluated_depsgraph_get();e=o.evaluated_get(d);M=e.to_mesh();P=np.zeros(len(M.vertices)*3,np.float32);M.vertices.foreach_get('co',P);return P.reshape(-1,3).astype(float)
