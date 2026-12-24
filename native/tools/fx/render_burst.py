"""The film of a burst in the air or on a wall (godot/assets/art/fx/fx_explosion_air_8x8.png): 64 frames of a volume of
turbulent fire and smoke that swells fast, cools from its rim inwards, rolls up as dark smoke and thins out, rendered
with Cycles. (The film it replaces opened into a ring with nothing in the middle.)

    python render_burst.py [first last]     (any Python with bpy, numpy and Pillow; the range renders part of the film)
    python render_burst.py join             puts the rendered frames together into the sheet
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "godot", "assets", "art", "fx", "fx_explosion_air_8x8.png")
TMP = os.environ.get("BURST_TMP", "/tmp/burst")
SIZE = 256
FRAMES = 64


def scene():
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.samples = 20
    s.cycles.use_denoising = True
    s.cycles.volume_bounces = 1
    s.cycles.volume_step_rate = 2.0
    s.render.threads_mode = "FIXED"
    s.render.threads = 1
    s.render.use_persistent_data = True
    s.render.film_transparent = True
    s.render.resolution_x = s.render.resolution_y = SIZE
    s.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    s.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.6, 0.65, 0.75, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.5
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.0
    cam.location = (0, -5, 0)
    cam.rotation_euler = (math.pi / 2, 0, 0)
    s.collection.objects.link(cam)
    s.camera = cam
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 4.0
    sun.rotation_euler = (math.radians(38), math.radians(18), 0)
    s.collection.objects.link(sun)
    bpy.ops.mesh.primitive_cube_add(size=2.0)
    mat = bpy.data.materials.new("fire")
    mat.use_nodes = True
    n, l = mat.node_tree.nodes, mat.node_tree.links
    n.clear()

    class V:
        """A value in the node tree, with arithmetic."""
        def __init__(self, sock): self.s = sock
        def op(self, kind, other=None, swap=False):
            m = n.new("ShaderNodeMath")
            m.operation = kind
            for i, x in enumerate(((other, self) if swap else (self, other))):
                if isinstance(x, V): l.new(x.s, m.inputs[i])
                elif x is not None: m.inputs[i].default_value = x
            return V(m.outputs[0])
        def __add__(self, o): return self.op("ADD", o)
        def __sub__(self, o): return self.op("SUBTRACT", o)
        def __rsub__(self, o): return self.op("SUBTRACT", o, True)
        def __mul__(self, o): return self.op("MULTIPLY", o)
        def clamp(self): return self.op("MAXIMUM", 0.0).op("MINIMUM", 1.0)

    def knob(name):
        v = n.new("ShaderNodeValue")
        v.name = name
        return V(v.outputs[0])

    coord = n.new("ShaderNodeTexCoord")
    place = n.new("ShaderNodeMapping")       # the ball's own space: 1 is its rim
    place.name = "place"
    l.new(coord.outputs["Object"], place.inputs["Vector"])

    def noise(scale, detail, w, rough=0.62):
        t = n.new("ShaderNodeTexNoise")
        t.noise_dimensions = "4D"
        t.inputs["Scale"].default_value = scale
        t.inputs["Detail"].default_value = detail
        t.inputs["Roughness"].default_value = rough
        l.new(place.outputs[0], t.inputs["Vector"])
        l.new(w.s, t.inputs["W"])
        return V(t.outputs[0])

    length = n.new("ShaderNodeVectorMath")
    length.operation = "LENGTH"
    l.new(place.outputs[0], length.inputs[0])
    r = V(length.outputs["Value"])
    w = knob("w")
    lumps = noise(1.9, 7.0, w)
    torn = noise(3.4, 4.0, w + 9.0)
    inside = 1.0 - r + (lumps - 0.5) * 1.9 - knob("erode") - (torn - 0.5) * knob("tear")
    inside = inside - (r * knob("radius") - 0.72).clamp() * 7.0      # never reaches the faces of the box it is drawn in
    density = (inside * 7.0).clamp() * knob("dense")
    heat = (knob("hot") + (lumps - 0.5) * 2.4 + (torn - 0.5) * 1.5 - r * 0.25).clamp()
    vol = n.new("ShaderNodeVolumePrincipled")
    vol.inputs["Color"].default_value = (0.36, 0.35, 0.345, 1)
    l.new(density.s, vol.inputs["Density"])
    ramp = n.new("ShaderNodeValToRGB")
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.0, (0.5, 0.04, 0.0, 1)
    e[1].position, e[1].color = 1.0, (1.0, 0.62, 0.2, 1)
    mid = e.new(0.45)
    mid.color = (1.0, 0.22, 0.02, 1)
    l.new(heat.s, ramp.inputs[0])
    l.new(ramp.outputs[0], vol.inputs["Emission Color"])
    glow = heat * heat * density * 2.2
    l.new(glow.s, vol.inputs["Emission Strength"])
    out = n.new("ShaderNodeOutputMaterial")
    l.new(vol.outputs[0], out.inputs["Volume"])
    bpy.context.object.data.materials.append(mat)
    return bpy, s, n


def render(first, last):
    os.makedirs(TMP, exist_ok=True)
    bpy, s, n = scene()
    for f in range(first, last):
        t = f / (FRAMES - 1)
        radius = 0.07 + 0.57 * (1 - math.exp(-t * 11)) + 0.13 * t
        n["place"].inputs["Scale"].default_value = (1 / radius,) * 3
        n["place"].inputs["Location"].default_value = (0, 0, -(0.02 + 0.13 * t) / radius)
        n["radius"].outputs[0].default_value = radius
        n["w"].outputs[0].default_value = 2.0 + 1.5 * t
        n["dense"].outputs[0].default_value = 34.0 * (1 - 0.86 * min(1, max(0, (t - 0.3) / 0.7)) ** 0.7)
        n["erode"].outputs[0].default_value = 0.05 + 0.85 * max(0, (t - 0.55) / 0.45) ** 1.5
        n["tear"].outputs[0].default_value = 0.5 + 1.6 * t
        n["hot"].outputs[0].default_value = 1.25 - 1.0 * min(1, t / 0.36) - 1.6 * max(0, t - 0.36)
        s.render.filepath = os.path.join(TMP, "burst_%02d.png" % f)
        bpy.ops.render.render(write_still=True)


def join():
    import numpy as np
    from PIL import Image
    sheet = np.zeros((SIZE * 8, SIZE * 8, 4), np.uint8)
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    edge = np.clip((0.99 - np.maximum(np.abs(x - SIZE / 2 + 0.5), np.abs(y - SIZE / 2 + 0.5)) / (SIZE / 2)) / 0.08, 0, 1)
    for f in range(FRAMES):
        a = np.asarray(Image.open(os.path.join(TMP, "burst_%02d.png" % f)).convert("RGBA")).astype(np.float32)
        w = np.clip((a[..., 0] - a[..., 2]) / 70.0, 0, 1)      # fire is orange, not cream: the game's tone curve pales it
        a[..., 1] *= 1 - 0.24 * w
        a[..., 2] *= 1 - 0.6 * w
        a[..., 3] *= edge * min(1.0, (FRAMES - 1 - f) / 12)
        r, c = divmod(f, 8)
        sheet[r * SIZE:(r + 1) * SIZE, c * SIZE:(c + 1) * SIZE] = a.astype(np.uint8)
    Image.fromarray(sheet).save(OUT)
    print("wrote", os.path.abspath(OUT))


if __name__ == "__main__":
    if sys.argv[1:2] == ["join"]:
        join()
    else:
        first, last = [int(v) for v in sys.argv[1:3]] or (0, FRAMES)
        render(first, last)
