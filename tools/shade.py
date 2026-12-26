"""Local ambient occlusion for our meshes. All rays use the Blender geometry.
No external textures or scene lighting needed. Invalidate per part on edits.
"""
from array import array
from math import cos, sin, sqrt, pi
from mathutils import Vector as V
from mathutils.bvhtree import BVHTree
import zlib

def occlude(obj,root):
    mesh=obj.data
    name=obj.name
    radius={'Chassis':.188,'Cabin':.115,'Wheel':.087,'Upright':.069,
            'Coil':.058,'Helmet':.065,'Sleeve':.053,'Pilot':.12,
            'Forearm':.049,'Steering':.047}.get(name,.036)
    samples=29 if name in ('Chassis','Wheel','Coil') else 48
    # Only acceleration data. Deleting the ignored build folder will cause
    # a complete deterministic re-bake next time the model is built.
    cache=root/'build'/'occlusion'
    cache.mkdir(parents=True,exist_ok=True)
    (cache.parent/'.gdignore').touch()
    pts=[v.co.copy() for v in mesh.vertices]
    normals=[v.normal.copy() for v in mesh.vertices]
    polys=[tuple(p.vertices) for p in mesh.polygons if mesh.materials[p.material_index].name!='Tint']
    checksum=zlib.crc32(array('f',(v for p in pts+normals for v in p)))
    checksum=zlib.crc32(array('i',(i for f in polys for i in f)),checksum)
    file=cache/f'{name}-{checksum:08x}-{samples}-{radius:.3f}-1.bin'
    values=array('f')
    if file.exists() and file.stat().st_size==len(pts)*16:
        values.frombytes(file.read_bytes())
    else:
        tree=BVHTree.FromPolygons(pts,polys)
        # Cosine-weighted, low-discrepancy hemisphere. The local range excludes
        # distant occluders like the far side of the passenger compartment.
        directions=[]
        for j in range(samples):
            angle=j*pi*(3.-sqrt(5.))
            r=sqrt((j+.5)/samples)
            directions.append(V((r*cos(angle),r*sin(angle),sqrt(1.-r*r))))
        for p,n in zip(pts,normals):
            amount=0.
            if n.length_squared>.01:
                q=n.to_track_quat('Z','Y')
                origin=p+n*.0014
                for d in directions:
                    loc,_,_,dist=tree.ray_cast(origin,q@d,radius)
                    if loc is not None:
                        amount+=(1.-dist/radius)**1.36
            ao=max(.18,(1.-.9*amount/samples)**1.48)
            values.extend((ao,ao,ao,1.))
        file.write_bytes(values.tobytes())
    attr=mesh.color_attributes.new(name='Cavity',type='FLOAT_COLOR',domain='POINT')
    attr.data.foreach_set('color',values)
    mesh.color_attributes.active_color_index=0
    mesh.color_attributes.render_color_index=0
    mesh.update()
    print('Occlusion:',name,'min',round(min(values),3),'mean',round(sum(values[::4])/len(pts),3),flush=True)
