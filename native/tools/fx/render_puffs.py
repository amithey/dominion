"""Sixteen puffs of smoke for the particle clouds of the game (godot/assets/art/fx/fx_puffs_4x4.png): small volumes of
torn noise, lit by a sun from above and rendered with Cycles, so a cloud built from them has lit crests, dark folds and
ragged edges. They are pale: the game tints them (soot, dust, vapour).

    python render_puffs.py [first last]     (any Python with bpy, numpy and Pillow; the range renders part of the set)
    python render_puffs.py join             puts the rendered puffs together into the sheet
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "godot", "assets", "art", "fx", "fx_puffs_4x4.png")
TMP = os.environ.get("PUFF_TMP", "/tmp/puffs")
SIZE = 256


def render(first, last):
    import bpy
    os.makedirs(TMP, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.cycles.samples = 40
    s.cycles.use_denoising = True
    s.cycles.volume_bounces = 3
    s.render.threads_mode = "FIXED"
    s.render.threads = 1
    s.render.film_transparent = True
    s.render.resolution_x = s.render.resolution_y = SIZE
    s.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    s.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.62, 0.75, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.55
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.0
    cam.location = (0, -5, 0)
    cam.rotation_euler = (math.pi / 2, 0, 0)
    s.collection.objects.link(cam)
    s.camera = cam
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 5.0
    sun.rotation_euler = (math.radians(38), math.radians(18), 0)
    s.collection.objects.link(sun)
    bpy.ops.mesh.primitive_cube_add(size=2.0)
    cube = bpy.context.object
    mat = bpy.data.materials.new("smoke")
    mat.use_nodes = True
    n, l = mat.node_tree.nodes, mat.node_tree.links
    n.clear()
    out = n.new("ShaderNodeOutputMaterial")
    vol = n.new("ShaderNodeVolumePrincipled")
    vol.inputs["Color"].default_value = (0.93, 0.93, 0.93, 1)
    vol.inputs["Anisotropy"].default_value = 0.2
    coord = n.new("ShaderNodeTexCoord")
    length = n.new("ShaderNodeVectorMath")
    length.operation = "LENGTH"
    big = n.new("ShaderNodeTexNoise")
    big.noise_dimensions = "4D"
    big.inputs["Scale"].default_value = 1.7
    big.inputs["Detail"].default_value = 6.0
    big.inputs["Roughness"].default_value = 0.6
    expr = [("SUBTRACT", None, 0.5), ("MULTIPLY", None, 1.75), ("ADD", None, None), ("SUBTRACT", 0.56, None), ("MULTIPLY", None, 46.0), ("MAXIMUM", None, 0.0)]
    maths = []
    for op, a, b in expr:
        m = n.new("ShaderNodeMath")
        m.operation = op
        if a is not None:
            m.inputs[0].default_value = a
        if b is not None:
            m.inputs[1].default_value = b
        maths.append(m)
    l.new(coord.outputs["Object"], length.inputs[0])
    l.new(coord.outputs["Object"], big.inputs["Vector"])
    l.new(big.outputs[0], maths[0].inputs[0])
    l.new(maths[0].outputs[0], maths[1].inputs[0])
    l.new(maths[1].outputs[0], maths[2].inputs[0])
    l.new(length.outputs["Value"], maths[2].inputs[1])
    l.new(maths[2].outputs[0], maths[3].inputs[1])
    l.new(maths[3].outputs[0], maths[4].inputs[0])
    l.new(maths[4].outputs[0], maths[5].inputs[0])
    l.new(maths[5].outputs[0], vol.inputs["Density"])
    l.new(vol.outputs[0], out.inputs["Volume"])
    cube.data.materials.append(mat)
    for i in range(first, last):
        big.inputs["W"].default_value = 3.7 + i * 5.3
        s.render.filepath = os.path.join(TMP, "puff_%02d.png" % i)
        bpy.ops.render.render(write_still=True)


def join():
    import numpy as np
    from PIL import Image
    sheet = np.zeros((SIZE * 4, SIZE * 4, 4), np.uint8)
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    d = np.hypot(x - SIZE / 2 + 0.5, y - SIZE / 2 + 0.5) / (SIZE / 2)
    edge = np.clip((0.99 - d) / 0.14, 0, 1)
    for i in range(16):
        a = np.asarray(Image.open(os.path.join(TMP, "puff_%02d.png" % i)).convert("RGBA")).astype(np.float32)
        alpha = a[..., 3] / 255 * edge
        rgb = a[..., :3].mean(-1)
        solid = alpha > 0.1
        lo, hi = np.percentile(rgb[solid], [3, 97])
        shade = np.clip((rgb - lo) / max(hi - lo, 1), 0, 1) * 0.55 + 0.45      # crests white, folds a little under half
        shade = np.where(alpha > 0.02, shade, 0.75) * 255
        r, c = divmod(i, 4)
        sheet[r * SIZE:(r + 1) * SIZE, c * SIZE:(c + 1) * SIZE] = np.dstack([shade, shade, shade, alpha * 255]).astype(np.uint8)
    Image.fromarray(sheet).save(OUT)
    print("wrote", os.path.abspath(OUT))


if __name__ == "__main__":
    if sys.argv[1:2] == ["join"]:
        join()
    else:
        first, last = [int(v) for v in sys.argv[1:3]] or (0, 16)
        render(first, last)
