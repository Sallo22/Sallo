"""Render the original SALLO emblem and forest with Blender 4.3."""
import math
import os
import random
import sys

import bpy
from mathutils import Vector

arguments = sys.argv[sys.argv.index("--") + 1:]
out = arguments[0]
only_marks = "--marks" in arguments
os.makedirs(out, exist_ok=True)
random.seed(420)


def material(name, shade, roughness=.45, subsurface=0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*shade, 1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*shade, 1)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Subsurface Weight"].default_value = subsurface
    return mat


def finish(obj, name, mat):
    obj.name = name
    obj.data.materials.append(mat)
    for face in obj.data.polygons:
        face.use_smooth = True
    return obj


def block(name, pos, dimensions, radius, mat):
    bpy.ops.mesh.primitive_cube_add(size=1, location=pos)
    obj = bpy.context.object
    obj.dimensions = dimensions
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    modifier = obj.modifiers.new("Rounded edges", "BEVEL")
    modifier.width = radius
    modifier.segments = 10
    obj.modifiers.new("Normals", "WEIGHTED_NORMAL")
    return finish(obj, name, mat)


def cone(name, pos, radius, top, depth, mat, vertices=10):
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius, radius2=top,
                                  depth=depth, location=pos)
    return finish(bpy.context.object, name, mat)


def direct(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def light(name, pos, target, color, energy, diameter):
    bpy.ops.object.light_add(type="AREA", location=pos)
    obj = bpy.context.object
    obj.name = name
    obj.data.energy, obj.data.color, obj.data.size = energy, color, diameter
    direct(obj, target)


def camera(location, target, lens):
    bpy.ops.object.camera_add(location=location)
    obj = bpy.context.object
    obj.data.lens = lens
    direct(obj, target)
    bpy.context.scene.camera = obj
    return obj


def emblem(z):
    cream = material("Vanilla porcelain", (.89, .80, .64), .25, .085)
    blush = material("Rose porcelain", (.55, .235, .218), .33, .05)
    lower = material("Ivory porcelain", (.74, .64, .49), .29, .06)
    for name, height, size, radius, mat in [
        ("Ivory base", .13, (1.61, 1.02, .28), .13, lower),
        ("Blush seam", .32, (1.65, 1.055, .18), .086, blush),
        ("Cream cap", .57, (1.69, 1.08, .42), .185, cream)
    ]:
        obj = block(name, (0, 0, z + height), size, radius, mat)
        obj.rotation_euler.z = math.radians(-13)


def studio():
    light("Warm softbox", (-3.2, -.7, 4.4), (0, 0, .25), (1, .79, .55), 490, 3.8)
    light("Sky fill", (2.4, -3, 2.7), (0, 0, .36), (.76, .86, 1), 140, 3)
    light("Porcelain rim", (1.5, 3.1, 4.3), (0, 0, .25), (1, .87, .67), 300, 2.9)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 18
    scene.cycles.use_denoising = False
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 3
    scene.world = bpy.data.worlds.new("Dark sage sky")
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (.26, .35, .28, 1)
    bg.inputs["Strength"].default_value = .35
    scene.view_settings.view_transform = "AgX"
    return scene


def render(name, x, y, transparent=False):
    scene = bpy.context.scene
    scene.render.resolution_x = x
    scene.render.resolution_y = y
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA" if transparent else "RGB"
    scene.render.film_transparent = transparent
    scene.render.filepath = os.path.join(out, name + ".png")
    bpy.ops.render.render(write_still=True)


reset()
emblem(0)
studio()
camera((3.4, -6.1, 3.9), (0, 0, .34), 86)
bpy.context.scene.cycles.samples = 112
render("Mark", 512, 512, True)

block("Charcoal studio floor", (0, 0, -.18), (200, 200, .26), .1,
      material("Charcoal olive", (.018, .026, .017), .43))
render("Icon", 1024, 1024)
if only_marks:
    sys.exit(0)

scene = reset()
studio()
floor = material("Forest floor", (.075, .13, .062), .92)
block("Forest floor", (0, 17, -1.8), (110, 90, 1), .2, floor)
table = material("Smoked oak", (.076, .039, .021), .55)
nt = table.node_tree
tex = nt.nodes.new("ShaderNodeTexNoise")
coords = nt.nodes.new("ShaderNodeTexCoord")
mapping = nt.nodes.new("ShaderNodeVectorMath")
mapping.operation = "MULTIPLY"
mapping.inputs[1].default_value = (1.4, 75, 9)
nt.links.new(coords.outputs["Generated"], mapping.inputs[0])
nt.links.new(mapping.outputs[0], tex.inputs["Vector"])
tex.inputs["Scale"].default_value = 2.4
ramp = nt.nodes.new("ShaderNodeValToRGB")
ramp.color_ramp.elements[0].color = (.027, .016, .009, 1)
ramp.color_ramp.elements[1].color = (.15, .085, .045, 1)
nt.links.new(tex.outputs["Fac"], ramp.inputs[0])
nt.links.new(ramp.outputs[0], nt.nodes.get("Principled BSDF").inputs["Base Color"])
block("Oak table", (0, -1.2, -.24), (11, 6, .38), .09, table)
ceramic = material("Olive clay", (.18, .20, .143), .24)
cone("Ceramic plate", (0, 0, .02), 1.03, 1.29, .14, ceramic, 128)
bpy.ops.mesh.primitive_torus_add(major_segments=128, minor_segments=18,
                                location=(0, 0, .084), major_radius=1.22, minor_radius=.061)
finish(bpy.context.object, "Plate lip", ceramic)
emblem(.13)

bark = [material("Pine bark", (v, v * .86, v * .61), .93) for v in (.069, .104, .142)]
needles = [material("Pine foliage", shade, .87) for shade in
           [(.029, .082, .034), (.042, .116, .042), (.061, .148, .056), (.079, .153, .078)]]
for i in range(125):
    x, y = random.uniform(-28, 28), random.uniform(3.6, 42)
    if y < 8 and abs(x) < 2.5:
        continue
    h = random.uniform(3.6, 11.8)
    ground = -1.27
    w = random.uniform(.11, .27) * h / 7
    cone("Scots pine trunk", (x, y, ground + h / 2), w, w * .32, h, random.choice(bark))
    for j in range(5):
        t = .42 + j * .103
        depth = h * (.27 - j * .021)
        radius = h * (.16 - j * .021) * random.uniform(.88, 1.14)
        cone("Pine crown", (x + random.uniform(-.15, .15), y, ground + h*t + depth/2),
             radius, radius * .12, depth, random.choice(needles), 9)

fog = bpy.data.materials.new("Morning mist")
fog.use_nodes = True
fog.node_tree.nodes.clear()
volume = fog.node_tree.nodes.new("ShaderNodeVolumeScatter")
volume.inputs["Color"].default_value = (.73, .83, .68, 1)
volume.inputs["Density"].default_value = .059
volume.inputs["Anisotropy"].default_value = .37
output = fog.node_tree.nodes.new("ShaderNodeOutputMaterial")
fog.node_tree.links.new(volume.outputs[0], output.inputs["Volume"])
block("Mist volume", (0, 23, 3), (73, 41, 12), .05, fog)
light("Morning sun", (-7.5, 8, 11), (0, 2, -.8), (1, .80, .49), 4300, 3.0)
bpy.ops.object.light_add(type="SUN", location=(-6, 8, 9))
sun = bpy.context.object
sun.data.energy = 1.5
sun.data.color = (1, .82, .60)
sun.data.angle = .08
direct(sun, (0, 0, 0))
cam = camera((3.1, -8.1, 2.72), (0, .3, .58), 50)
cam.data.dof.use_dof = True
cam.data.dof.focus_distance = (cam.location - Vector((0, 0, .5))).length
cam.data.dof.aperture_fstop = 3.2
render("Forest", 3840, 2520)
