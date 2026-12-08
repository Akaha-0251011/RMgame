"""Build the Roguelike kit with Blender 5.3.

Run blender -b --factory-startup --python-exit-code 1 --python build_modules.py.
Coordinates are Blender X/right, Y/back, Z/up (glTF front is +Z).
"""
from pathlib import Path
import math
import shutil
import struct
import tempfile
import zlib

import bpy
import numpy as np
from mathutils import Vector

SOURCE = Path(__file__).resolve().parent
OUTPUT = SOURCE.parents[2] / "godot-demo/assets/models/roguelike"
SIZE = 1024
INK = "#202936"
STEEL = "#485362"
LIGHT = "#5e6c7c"
AMBER = "#f2a93b"
MINT = "#45e3a8"
HIGHLAND_GREEN = "#58df72"
CYAN = "#4ec9e6"
YELLOW = "#ffd23f"


def rgb(hex_color):
    return tuple(bytes.fromhex(hex_color[1:]))


def linear(hex_color):
    return tuple(((v / 255 + .055) / 1.055) ** 2.4 if v > 10 else v / 3294.6
                 for v in rgb(hex_color))


def png_chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def panel_image(name, base, motif):
    """Paint the UV faces at 1024 px with solid, hard-edged value breaks."""
    x, y = np.meshgrid(np.arange(SIZE), np.arange(SIZE))
    pixels = np.full((SIZE, SIZE, 3), rgb(base), dtype=np.uint8)

    def rect(left, top, right, bottom, color):
        pixels[top:bottom, left:right] = rgb(color)

    def chamfer(inset, cut, color):
        d = SIZE - 1
        mask = ((x >= inset) & (x <= d - inset) & (y >= inset) & (y <= d - inset)
                & (x + y >= cut) & (d - x + y >= cut)
                & (x + d - y >= cut) & (2 * d - x - y >= cut))
        pixels[mask] = rgb(color)

    chamfer(5, 36, INK)
    chamfer(13, 47, "#778596")
    chamfer(23, 58, "#35414f")
    chamfer(45, 100, INK)
    chamfer(52, 110, base)
    rect(110, 55, 914, 60, "#677586")
    rect(110, 954, 914, 962, "#394554")

    if motif == "hazard":
        rect(110, 320, 914, 704, INK)
        mask = (x >= 126) & (x < 898) & (y >= 338) & (y < 686)
        pixels[mask] = rgb("#384251")
        pixels[mask & ((x + y) % 220 < 96)] = rgb("#ae7941")
    elif motif in ("tunnel", "tunnel_cross"):
        axes = [(x, y)]
        if motif == "tunnel_cross":
            axes.append((y, x))
        for across, along in axes:
            wide = 220 if len(axes) == 2 else 399
            offset = np.abs(across - 512)
            for distance in (along, SIZE - 1 - along):
                band = (offset < wide) & (distance >= 96) & (distance < 187)
                pixels[band] = rgb(INK)
                pixels[band & ((across + distance) % 158 < 72)] = rgb("#db9a3b")
                tip = 233 + offset * .82
                head = (offset < 106) & (distance >= tip) & (distance < tip + 43)
                shaft = (offset < 22) & (distance >= 251) & (distance < 395)
                pixels[head | shaft] = rgb("#d0e2ee")
    elif motif == "perforated":
        for cy in range(156, 877, 80):
            for cx in range(192 + (cy // 80 % 2) * 32, 854, 80):
                pixels[(x - cx)**2 + (y - cy)**2 < 15**2] = rgb("#6a7887")
                pixels[(x - cx)**2 + (y - cy + 4)**2 < 12**2] = rgb("#212b36")
    elif motif == "drain":
        for cy in (260, 510, 760):
            rect(108, cy, 916, cy + 12, "#425060")
    elif motif == "hatch":
        for start in (135, 808):
            rect(start, 135, start + 80, 148, "#778596")
            rect(start, 154, start + 43, 161, "#657385")
        rect(438, 881, 586, 888, "#697989")

    if motif in ("lane", "perforated", "drain"):
        # PNG row zero maps to the ramp's high end. The machined bevel reads
        # over the perforations and seams without relying on the side lights.
        across = np.abs(x - 512)
        spread = 176 if motif == "lane" else 142
        for start in (146, 410, 674):
            tip = start + across * .61
            pixels[(across <= spread + 8) & (y >= tip - 7) & (y < tip + 46)] = rgb("#293847")
            pixels[(across <= spread) & (y >= tip) & (y < tip + 35)] = rgb("#aebbc3")
            pixels[(across <= spread) & (y >= tip + 26) & (y < tip + 37)] = rgb("#778d9a")

    for cx, cy in ((95, 95), (929, 95), (95, 929), (929, 929)):
        pixels[(x - cx)**2 + (y - cy)**2 <= 17**2] = rgb(INK)
        pixels[(x - cx)**2 + (y - cy)**2 <= 11**2] = rgb("#8796a5")
        rect(cx - 9, cy - 2, cx + 9, cy + 3, "#33404c")

    raw = b"".join(b"\0" + row.tobytes() for row in pixels)
    data = (b"\x89PNG\r\n\x1a\n"
            + png_chunk(b"IHDR", struct.pack(">2I5B", SIZE, SIZE, 8, 2, 0, 0, 0))
            + png_chunk(b"IDAT", zlib.compress(raw, 9))
            + png_chunk(b"IEND", b""))
    path = Path(TEXTURE_SOURCES.name) / (name + ".png")
    path.write_bytes(data)
    image = bpy.data.images.load(str(path))
    image.pack()
    return image


def material(name, color, motif=None, emission=0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*linear(color), 1)
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = mat.diffuse_color
    shader.inputs["Roughness"].default_value = .74 if not emission else .46
    if motif:
        texture = mat.node_tree.nodes.new("ShaderNodeTexImage")
        texture.image = panel_image(name, color, motif)
        mat.node_tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
    if emission:
        shader.inputs["Emission Color"].default_value = mat.diffuse_color
        shader.inputs["Emission Strength"].default_value = emission
    return mat


def mesh_part(name, vertices, faces, material_list, face_materials, bevel=0, uvs=None):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    for mat in material_list:
        mesh.materials.append(mat)
    uv_layer = mesh.uv_layers.new(name="UVMap")
    for polygon, index in zip(mesh.polygons, face_materials):
        polygon.material_index = index
        coords = uvs[polygon.index] if uvs else ((0, 0), (1, 0), (1, 1), (0, 1))
        for loop, uv in zip(polygon.loop_indices, coords):
            uv_layer.data[loop].uv = uv
    if bevel:
        modifier = obj.modifiers.new("Hard chamfers", "BEVEL")
        modifier.width = bevel
        modifier.segments = 1
        modifier.affect = "EDGES"
        modifier.material = len(material_list) - 1
    return obj


def box(name, location, size, body, top=None, bevel=.008):
    x, y, z = (dimension / 2 for dimension in size)
    vertices = [(-x,-y,-z), (x,-y,-z), (x,y,-z), (-x,y,-z),
                (-x,-y,z), (x,-y,z), (x,y,z), (-x,y,z)]
    faces = [(3,2,1,0), (0,1,5,4), (1,2,6,5), (2,3,7,6), (3,0,4,7), (4,5,6,7)]
    obj = mesh_part(name, vertices, faces, [body, top or body, EDGE if bevel else body],
                    [0, 0, 0, 0, 0, 1], bevel)
    obj.location = location
    return obj


def armor_slab(name, z0, z1, width=.998, depth=.998, location=(0, 0), top=None):
    return box(name, (*location, (z0 + z1) / 2), (width, depth, z1 - z0), ARMOR, top)


def lamp(name, location, size, color, bezel=True):
    if bezel:
        shell = tuple(value + .015 for value in size)
        box(name + " recess", location, shell, INSET, bevel=.003)
    box(name + " lens", location, tuple(value + .020 if value == min(size) and bezel else value
                                       for value in size), color, bevel=0)


def floor(variant="base"):
    armor_slab("Deck underframe", -.08, -.018, top=INSET)
    if variant == "quad":
        for x in (-.224, .224):
            for y in (-.224, .224):
                armor_slab("Quarter plate", -.022, 0, .435, .435, (x,y), PANEL)
    elif variant == "grate":
        armor_slab("Grate well", -.025, -.018, .78, .8, top=INSET)
        for x in (-.432, .432):
            armor_slab("Grate jamb", -.025, 0, .132, .996, (x, 0), PANEL)
        for y in (-.432, .432):
            armor_slab("Grate end cap", -.025, 0, .732, .132, (0, y), PANEL)
        for i in range(11):
            y = (i - 5) * .063
            box("Recessed louver", (0, y, -.010), (.73, .043, .020), ARMOR, LIGHT_ARMOR, .005)
    else:
        armor_slab("Machined face", -.024, 0, .976, .976, top=PANEL)


def highland(variant="base", tall=False):
    if variant == "base" and not tall:
        highland_base()
        return
    height = .5 if tall else .25
    for z in (0, .25) if tall else (0,):
        armor_slab("Tier footing and seam", z, z+.038, .996, .996, top=INSET)
        armor_slab("Tier graphite cladding", z+.034, z+.228, .965, .965)
        armor_slab("Tier armor ledge", z+.226, z+.248, .998, .998, top=PANEL)
        platform_face(variant, z)
        for turn in range(3):
            before = set(bpy.data.objects)
            platform_face(variant, z)
            face = set(bpy.data.objects) - before
            for _ in range(turn + 1):
                rotate_parts(face)
    armor_slab("Crown", height-.003, height-.002, .924, .924, top=INSET)
    for x in (-.213, .213):
        for y in (-.213, .213):
            armor_slab("Crown quarter armor", height-.006, height-.001, .410, .410, (x, y), PANEL)
    for side in (-1, 1):
        box("Green edge inlay", (0, side*.44, height-.001), (.89,.013,.002), PLATFORM_GREEN, bevel=0)
        box("Green edge inlay", (side*.44, 0, height-.001), (.013,.867,.002), PLATFORM_GREEN, bevel=0)


def platform_face(variant, z):
    box("Recessed face plate", (0,-.480,z+.127), (.856,.014,.151), PANEL)
    if variant == "base":
        for x in (-.263, .263):
            lamp("Tier lamp", (x,-.485,z+.124), (.16,.007,.024), GOLD)
    else:
        for x in (-.235, .235):
            if variant == "b":
                slats(x, -.490, z+.125, .26, .100)
            else:
                box("Diagonal enamel insert", (x,-.488,z+.126), (.27,.016,.116), HAZARD, bevel=.003)
        lamp("Tier center lamp", (0,-.486,z+.124), (.12,.008,.023), GOLD)


def slats(x, y, z, width, height):
    box("Vent pocket", (x,y,z), (width,.014,height), INSET, bevel=.003)
    for i in range(4):
        box("Vent louver", (x,y-.008,z+(i-1.5)*height/5),
            (width*.88,.008,height*.095), LIGHT_ARMOR, bevel=.001)


def highland_base():
    armor_slab("Platform foot", 0, .064)
    armor_slab("Platform cladding", .060, .209, .982, .982)
    armor_slab("Armored top", .207, .249, top=PANEL)
    for side in (-1, 1):
        lamp("Platform face lamp", (0, side*.490, .117), (.37, .008, .031), GOLD)
        lamp("Platform side lamp", (side*.490, 0, .117), (.008, .37, .031), GOLD)
        box("Top edge inlay", (0, side*.431, .249), (.884, .022, .002), PLATFORM_GREEN, bevel=0)
        box("Top edge inlay", (side*.431, 0, .249), (.022, .84, .002), PLATFORM_GREEN, bevel=0)


def extrusion(name, profile, y0, y1, side, cap, bevel):
    """Extrude a counterclockwise X/Z profile in the Blender back direction."""
    n = len(profile)
    vertices = [(x, y, z) for y in (y0, y1) for x, z in profile]
    faces = [tuple(range(n)), tuple(reversed(range(n, 2*n)))]
    uvs = []
    for face in faces:
        points = [vertices[i] for i in face]
        width = max(p[0] for p in points) - min(p[0] for p in points)
        height = max(p[2] for p in points) - min(p[2] for p in points)
        uvs.append(tuple(((p[0]-min(q[0] for q in points))/width,
                          (p[2]-min(q[2] for q in points))/height) for p in points))
    for i in range(n):
        j = (i + 1) % n
        faces.append((j, i, i+n, j+n))
        uvs.append(((0,0), (1,0), (1,1), (0,1)))
    face_materials = [1, 1] + [2 if 1 <= i <= 5 else 0 for i in range(n)]
    return mesh_part(name, vertices, faces, [side, cap, INSET, EDGE], face_materials, bevel, uvs)


def tunnel_profile():
    # The chamfer starts above the clear 0.70 x 0.35 rectangle.
    return [(-.5,0),(-.35,0),(-.35,.366),(-.325,.385),(.325,.385),
               (.35,.366),(.35,0),(.5,0),(.5,.388),(.438,.45),
               (-.438,.45),(-.5,.388)]


def tunnel_collars(profile):
    for y0, y1, direction in ((-.496, -.433, -1), (.433, .496, 1)):
        extrusion("Armored portal collar", profile, y0, y1, ARMOR, PANEL, .008)
        y = y0 if direction < 0 else y1
        lamp("Portal header", (0, y - direction*.010, .395), (.40,.008,.025), GOLD)
        for x in (-.391,.391):
            lamp("Portal jamb", (x, y - direction*.013, .18), (.024,.008,.135), GOLD)


def rotate_parts(parts):
    for obj in parts:
        x, y, z = obj.location
        obj.location = (-y, x, z)
        obj.rotation_euler.z += math.pi / 2


def tunnel(side_to_side=False, variant="base"):
    before = set(bpy.data.objects)
    profile = tunnel_profile()
    shell_width = .468 if side_to_side else .5
    shell = [(max(-shell_width, min(shell_width, x)), min(z, .423)) for x, z in profile]
    extrusion("Continuous tunnel shell", shell, -.438, .438, PANEL, ARMOR, .007)
    box("Recessed portal roof armor", (0,0,.432), (.872,.904,.020), INSET, PORTAL, .006)
    for x in (-.365,.365):
        box("Longitudinal roof stiffener", (x,0,.444), (.034,.635,.012), LIGHT_ARMOR, bevel=.003)
    tunnel_collars(profile)
    box("Recessed ceiling lamp", (0,0,.377), (.04,.74,.009), GOLD, bevel=0)
    for x in (-.355,.355):
        for y in (-.22,.22):
            # Recessed wall lights remain behind the clear opening.
            box("Recessed interior light", (x, y, .087), (.010,.27,.025), GOLD, bevel=0)
    if variant != "base":
        for direction in (-1, 1):
            y = direction*.491
            if variant == "b":
                for x in (-.29, .29):
                    # Mount the louvers above the checked headroom rectangle.
                    if direction < 0:
                        slats(x, y+.003, .422, .13, .036)
                    else:
                        before_vent = set(bpy.data.objects)
                        slats(-x, -y+.003, .422, .13, .036)
                        vent = set(bpy.data.objects) - before_vent
                        rotate_parts(vent)
                        rotate_parts(vent)
            else:
                box("Warning header enamel", (0,y,.427), (.71,.015,.034), HAZARD, bevel=.002)
    if side_to_side:
        rotate_parts(set(bpy.data.objects) - before)
        for side in (-1, 1):
            box("Sealed front and rear armor", (0,side*.466,.206), (.70,.062,.335), PANEL, bevel=.016)
            box("Inset warning panel", (0,side*.492,.168), (.56,.014,.195), HAZARD, bevel=.006)
            lamp("Side service light", (0,side*.483,.284), (.37,.013,.022), GOLD)


def tunnel_cross():
    for x in (-.425,.425):
        for y in (-.425,.425):
            box("Corner load-bearing column", (x,y,.21), (.15,.15,.42), PANEL, bevel=.013)
    box("Four-way roof armor", (0,0,.412), (.872,.872,.060), INSET, PORTAL_CROSS, .008)
    profile = [(max(-.43, min(.43, x)), z) for x, z in tunnel_profile()]
    tunnel_collars(profile)
    before = set(bpy.data.objects)
    tunnel_collars(profile)
    rotate_parts(set(bpy.data.objects) - before)
    for y in (-.26,.26):
        box("Recessed ceiling lamp", (0,y,.378), (.048,.27,.010), GOLD, bevel=0)
    for x in (-.26,.26):
        box("Recessed ceiling lamp", (x,0,.378), (.27,.048,.010), GOLD, bevel=0)


def wall():
    armor_slab("Wall plinth", 0, .08)
    box("Closed bulkhead", (0,0,.267), (.982,.86,.407), ARMOR, bevel=.043)
    armor_slab("Top cap", .443, .50, .922,.805, top=HAZARD)
    for y in (-.435, .435):
        box("Hazard armor", (0,y,.256), (.72,.066,.236), HAZARD, bevel=.021)
        for x in (-.415,.415):
            box("Impact rib", (x,y,.257), (.12,.115,.316), PANEL, bevel=.025)
        lamp("Warning lamp", (0,y,.405), (.38,.016,.032), GOLD)


def supply():
    floor()
    armor_slab("Magazine base", 0,.062,.70,.40)
    for x in (-.318,.318):
        box("Magazine end armor", (x,0,.211), (.064,.38,.378), PANEL, bevel=.012)
    for y in (-.168,.168):
        box("Open magazine wall", (0,y,.211), (.648,.064,.378), PANEL, LIGHT_ARMOR, .013)
    box("Recessed cartridge tray", (0,0,.292), (.60,.29,.033), INSET)
    for y in (-.108,-.037,.037,.108):
        for i in range(8):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=.029,
                                                location=((i-3.5)*.071,y,.338))
            pellet = bpy.context.object
            pellet.name = "17 mm supply pellet"
            pellet.data.materials.append(PELLET)
    lamp("Supply status strip", (0,-.183,.157), (.31,.014,.034), GREEN)
    for x in (-.26,.26):
        box("Retention clamp", (x,-.181,.22), (.060,.037,.18), EDGE)


def boundary(variant="base"):
    # Backward from the playfield-facing foot at Y=0.
    # Keep solid steel below the wall and offset its face from the lens plane.
    armor_slab("Wall shoe", 0,.053,.999,.178,(0,.091))
    box("Boundary body", (0,.093,.181), (.998,.17,.274), ARMOR, bevel=.015)
    armor_slab("Boundary cap", .306,.354,.999,.18,(0,.09), PANEL)
    for x in (-.465,.465):
        box("Cap end armor", (x,.09,.339), (.069,.18,.042), EDGE, bevel=.007)
    for x in (-.323,0,.323):
        box("Boundary armor panel", (x,.021,.172), (.306,.042,.203), PANEL, bevel=.012)
        if variant == "b":
            for rib in (-.09, 0, .09):
                box("Vertical reinforcement", (x+rib,.011,.175), (.025,.022,.171), LIGHT_ARMOR, bevel=.005)
        elif variant == "c":
            box("Diagonal enamel insert", (x,.009,.177), (.265,.018,.135), HAZARD, bevel=.004)
    box("Continuous cyan footing", (0,.006,.038), (.999,.012,.020), GUARD_CYAN, bevel=0)
    for x in (-.28,.28):
        lamp("Boundary warning light", (x,.061,.356), (.26,.034,.008), GOLD, False)


def boundary_corner():
    box("Corner post footing", (0,0,.028), (.18,.18,.056), ARMOR, bevel=.004)
    box("Corner post steel", (0,0,.186), (.175,.175,.282), PANEL, bevel=.013)
    box("Corner post crown", (0,0,.338), (.18,.18,.044), LIGHT_ARMOR, bevel=.009)
    for side in (-1, 1):
        box("Cyan wraparound footing", (0,side*.085,.038), (.162,.010,.020), GUARD_CYAN, bevel=0)
        box("Cyan wraparound footing", (side*.085,0,.038), (.010,.162,.020), GUARD_CYAN, bevel=0)
    box("Corner marker lens", (0,0,.358), (.055,.055,.004), GOLD, bevel=.001)


def board_boundary():
    # Overscan the footing so every edge texel belongs to solid armor.
    box("Continuous board footing", (0,0,.116), (1.14,1.20,.232), RIM_BASE, bevel=0)
    box("Chamfered perimeter cap", (0,0,.243), (.994,.988,.102), RIM_STEEL, RIM_PANEL, .037)
    for x in (-.31,.31):
        box("Recessed warning socket", (x,-.32,.296), (.121,.039,.008), INSET, bevel=.003)
        box("Low-output warning marker", (x,-.32,.302), (.085,.013,.006), RIM_AMBER, bevel=0)


def ramp(variant="base"):
    vertices = [(-.5,-.5,0),(.5,-.5,0),(.5,.5,0),(-.5,.5,0),
                (-.5,.5,.25),(.5,.5,.25)]
    faces = [(3,2,1,0),(0,1,5,4),(1,2,5),(2,3,4,5),(3,0,4)]
    surface = {"base": RAMP_PLATE, "b": GRIP, "c": LANE}[variant]
    # UV v increases uphill. The directional enamel points toward the high end.
    mesh_part("One-in-four ramp", vertices, faces, [ARMOR, surface], [0,1,0,0,0])
    for x in (-.44,.44):
        for y in (-.36,-.12,.12,.36):
            strip = box("Ramp inset light", (x,y,(y+.5)*.25-.001), (.035,.176,.003),
                        BLUE if variant == "b" else GOLD, bevel=0)
            strip.rotation_euler.x = math.atan(.25)


def export(name, build, preview_position):
    bpy.ops.object.select_all(action="DESELECT")
    before = set(bpy.data.objects)
    build()
    parts = sorted(set(bpy.data.objects) - before, key=lambda item: item.name)
    collection = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(collection)
    root = bpy.data.objects.new(name, None)
    collection.objects.link(root)
    root.select_set(True)
    for obj in parts:
        for old in list(obj.users_collection):
            old.objects.unlink(obj)
        collection.objects.link(obj)
        obj.parent = root
        obj.select_set(True)
    bpy.context.view_layer.objects.active = root
    bpy.ops.export_scene.gltf(filepath=str(OUTPUT / (name + ".glb")), export_format="GLB",
                              use_selection=True, export_apply=True)
    root.location = preview_position


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    OUTPUT.mkdir(parents=True, exist_ok=True)
    TEXTURE_SOURCES = tempfile.TemporaryDirectory(prefix="roguelike-textures-")
    INSET = material("Graphite recess", INK)
    EDGE = material("Hard steel chamfer", "#758498")
    ARMOR = material("Graphite cladding", STEEL, "plain")
    LIGHT_ARMOR = material("Machined steel", LIGHT)
    PANEL = material("Inset armor plate", LIGHT, "hatch")
    HAZARD = material("Factory hazard enamel", STEEL, "hazard")
    PORTAL = material("Tunnel warning and guidance", "#394654", "tunnel")
    PORTAL_CROSS = material("Four-way portal guidance", "#394654", "tunnel_cross")
    LANE = material("Ramp directional enamel", LIGHT, "lane")
    GRIP = material("Perforated anti-skid face", LIGHT, "perforated")
    RAMP_PLATE = material("Ramp plate seams", LIGHT, "drain")
    GOLD = material("Amber lens", AMBER, emission=.65)
    GREEN = material("Mint lens", MINT, emission=.50)
    PLATFORM_GREEN = material("Highland green inlay", HIGHLAND_GREEN, emission=.35)
    BLUE = material("Cyan lens", CYAN, emission=.50)
    GUARD_CYAN = material("Guard footing lens", "#3aa6c2", emission=.25)
    RIM_BASE = material("Perimeter footing", "#26323f")
    RIM_STEEL = material("Perimeter bevel", "#45576a")
    RIM_PANEL = material("Perimeter armor", "#364453", "plain")
    RIM_AMBER = material("Perimeter warning marker", "#a98049", emission=.10)
    PELLET = material("Yellow supply polymer", YELLOW)
    import sys
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(SOURCE))
    from scene_props import prop_modules

    modules = [
        ("F01_floor_base", floor), ("F01_floor_grate", lambda: floor("grate")),
        ("F01_floor_quad", lambda: floor("quad")), ("H01_highland", highland),
        ("T01_tunnel_ud", tunnel), ("W01_wall", wall), ("S01_supply", supply),
        ("B01_boundary", boundary), ("R01_ramp", ramp),
        ("B01_boundary_board", board_boundary),
        ("T01_tunnel_lr", lambda: tunnel(True)), ("T01_tunnel_cross", tunnel_cross),
        ("H01_highland_b", lambda: highland("b")), ("H01_highland_c", lambda: highland("c")),
        ("H02_highland_tall", lambda: highland(tall=True)),
        ("H02_highland_tall_b", lambda: highland("b", True)),
        ("H02_highland_tall_c", lambda: highland("c", True)),
        ("R01_ramp_b", lambda: ramp("b")), ("R01_ramp_c", lambda: ramp("c")),
        ("T01_tunnel_ud_b", lambda: tunnel(variant="b")),
        ("T01_tunnel_lr_b", lambda: tunnel(True, "b")),
        ("T01_tunnel_ud_c", lambda: tunnel(variant="c")),
        ("T01_tunnel_lr_c", lambda: tunnel(True, "c")),
        ("B01_boundary_b", lambda: boundary("b")), ("B01_boundary_c", lambda: boundary("c")),
        ("B01_boundary_corner", boundary_corner),
    ]
    modules.extend(prop_modules(box, mesh_part, material, {
        "graphite": INSET, "steel": LIGHT_ARMOR, "edge": EDGE, "amber": GOLD,
        "cyan": BLUE, "mint": GREEN, "armor": PANEL, "yellow": PELLET,
    }))
    for i, (name, build) in enumerate(modules):
        export(name, build, ((i % 3)*1.5, (i // 3)*1.5, 0))
    shutil.copyfile(OUTPUT / "T01_tunnel_ud.glb", OUTPUT / "T01_tunnel.glb")
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                region = area.spaces.active.region_3d
                region.view_location = Vector((1.5,1.5,0))
                region.view_distance = 7
                direction = Vector((4,-6,5))
                region.view_rotation = direction.to_track_quat("Z", "Y")
                area.spaces.active.shading.color_type = "MATERIAL"
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "roguelike_modules.blend"), relative_remap=False)
    TEXTURE_SOURCES.cleanup()

