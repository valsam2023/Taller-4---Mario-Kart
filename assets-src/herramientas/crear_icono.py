"""Renderiza el icono de Nieve Veloz (1024x1024) con el trineo de Luna, sin abrir tu Blender.
  blender.exe -b assets-src/competidores/trineo_luna.blend --python assets-src/herramientas/crear_icono.py
Salida: assets-src/icono/icono_1024.png
"""
import bpy, math, os
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sc = bpy.context.scene
for n in ("Suelo_nieve", "Sol"):
    if n in bpy.data.objects: bpy.data.objects[n].hide_render = True
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "STUDIO"; sc.display.shading.color_type = "MATERIAL"
sc.display.shading.show_object_outline = True
sc.render.resolution_x = sc.render.resolution_y = 1024
if sc.world is None: sc.world = bpy.data.worlds.new("w")
sc.world.color = (0.012, 0.040, 0.13)
if sc.camera is None:
    cd = bpy.data.cameras.new("cam"); co = bpy.data.objects.new("cam", cd); sc.collection.objects.link(co); sc.camera = co
cam = sc.camera; cam.data.lens = 62
# vista 3/4 desde atrás-izquierda, como en el juego pero más cerca
cam.location = (-3.6, 4.9, 2.7)
tgt = bpy.data.objects.new("objetivo", None); tgt.location = (0.05, 0.0, 0.8); sc.collection.objects.link(tgt)
tc = cam.constraints.new("TRACK_TO"); tc.target = tgt; tc.track_axis = "TRACK_NEGATIVE_Z"; tc.up_axis = "UP_Y"
sc.render.filepath = os.path.join(ROOT, "assets-src", "icono", "icono_1024.png")
bpy.ops.render.render(write_still=True)
