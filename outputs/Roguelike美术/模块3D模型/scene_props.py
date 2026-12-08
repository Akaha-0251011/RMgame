"""Industrial fittings with a centered rear mount or a ground-centered foot."""
from math import cos, pi, sin, tau

import bpy


def prop_modules(box, mesh_part, material, palette):
    graphite = palette["graphite"]
    steel = palette["steel"]
    edge = palette["edge"]
    amber = palette["amber"]
    cyan = palette["cyan"]
    mint = palette["mint"]
    armor = palette["armor"]
    yellow = palette["yellow"]
    red = material("Red fault lens", "#ec5345", emission=.65)
    glass = material("Tinted coolant sight glass", "#7ccfdb")
    shader = glass.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Alpha"].default_value = .25
    shader.inputs["Roughness"].default_value = .18
    glass.surface_render_method = "BLENDED"
    liquid = material("Luminous coolant", "#33dba9", emission=.42)
    liquid.node_tree.nodes.get("Principled BSDF").inputs["Alpha"].default_value = .80
    liquid.surface_render_method = "BLENDED"

    def housing(name, width, height, depth, mat=armor):
        return box(name, (0,-depth/2,0), (width,depth,height), mat, bevel=.012)

    def cylinder(name, at, radius, length, mat, axis="z", vertices=24):
        rotation = {"x": (0,pi/2,0), "y": (pi/2,0,0), "z": (0,0,0)}[axis]
        bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=length,
                                           location=at, rotation=rotation)
        cylinder = bpy.context.object
        cylinder.name = name
        cylinder.data.materials.append(mat)
        for polygon in cylinder.data.polygons:
            if len(polygon.vertices) == 4:
                polygon.use_smooth = True
        return cylinder

    def face_bolts(width, height, y):
        for x in (-width/2, width/2):
            for z in (-height/2, height/2):
                cylinder("Steel socket fastener", (x,y,z), .013, .010, edge, "y", 8)

    def cowling(name, x, radius, y):
        count = 32
        vertices = [(x+r*cos(tau*i/count), depth, r*sin(tau*i/count))
                    for depth in (y+.015,y-.013) for r in (radius-.026,radius)
                    for i in range(count)]
        faces = []
        for i in range(count):
            j = (i+1) % count
            faces.extend(((i,j,j+count,i+count),
                          (i+count,j+count,j+3*count,i+3*count),
                          (i+3*count,j+3*count,j+2*count,i+2*count),
                          (i+2*count,j+2*count,j,i)))
        mesh_part(name, vertices, faces, [steel], [0]*len(faces))

    def fan(x, radius, face_y, bars=False):
        cylinder("Recessed fan cavity", (x,face_y+.026,0), radius, .012, graphite, "y")
        cowling("Chamfered fan cowling", x, radius, face_y)
        for i in range(7):
            angle = tau*i/7
            outline = [(.13,0),(.47,-.13),(.95,-.22),(.92,.06),(.53,.28),(.17,.22)]
            points = [(x+radius*r*cos(angle+a), face_y+.012, radius*r*sin(angle+a))
                      for r,a in outline]
            blade = mesh_part("Pitched rotor blade", points, [tuple(range(len(points)))], [steel], [0])
            blade.modifiers.new("Blade gauge", "SOLIDIFY").thickness = .008
        cylinder("Rotor hub", (x,face_y+.004,0), radius*.19, .025, edge, "y")
        if bars:
            for z in (-radius*.58,0,radius*.58):
                span = 2*(radius**2-z*z)**.5-.018
                box("Protective grille bar", (x,face_y-.009,z), (span,.012,.011), steel, bevel=.003)

    def strip_light():
        housing("Recessed strip housing", .60,.08,.091, steel)
        box("Black optical channel", (0,-.095,0), (.52,.021,.052), graphite, bevel=.004)
        box("Amber tube lens", (0,-.110,0), (.48,.020,.034), amber, bevel=.003)
        for x in (-.273,.273):
            box("Cyan service indicator", (x,-.092,0), (.025,.018,.022), cyan, bevel=.002)

    def wall_fan():
        housing("Axial fan backplate", .60,.60,.065)
        fan(0,.265,-.105,True)
        face_bolts(.53,.53,-.068)

    def dual_fan():
        housing("Double cooling unit", 1.0,.54,.111)
        for x in (-.246,.246):
            fan(x,.219,-.167)
        face_bolts(.927,.475,-.118)
        for z in (-.235,.235):
            box("Amber fan status", (0,-.147,z), (.064,.035,.018), amber, bevel=.003)

    def coolant_pipe():
        # Sweep the bend in the X/Z plane between the two straight runs.
        path = [(-.456,.15,0)]
        for i in range(13):
            a = pi*i/24
            path.append((.09+.24*sin(a),.39-.24*cos(a),a))
        path.append((.33,.735,pi/2))
        count = 24
        vertices = [(x-.105*sin(a)*sin(tau*i/count), .105*cos(tau*i/count),
                     z+.105*cos(a)*sin(tau*i/count))
                    for x,z,a in path for i in range(count)]
        faces = [(row*count+i, row*count+(i+1)%count,
                  (row+1)*count+(i+1)%count, (row+1)*count+i)
                 for row in range(len(path)-1) for i in range(count)]
        pipe = mesh_part("Continuous bend tube", vertices, faces, [steel], [0]*len(faces))
        for face in pipe.data.polygons:
            face.use_smooth = True
        cylinder("Horizontal flange", (-.459,0,.15), .15, .042, edge, "x")
        cylinder("Vertical flange", (.33,0,.738), .15, .044, edge)
        cylinder("Recessed left mouth", (-.480,0,.15), .092, .001, graphite, "x")
        cylinder("Recessed top mouth", (.33,0,.760), .092, .001, graphite)
        cylinder("Cyan coolant collar", (-.201,0,.15), .115, .042, cyan, "x")
        cylinder("Amber service collar", (.33,0,.685), .116, .028, amber)
        for i in range(8):
            theta = tau*i/8
            u, v = .123*cos(theta), .123*sin(theta)
            cylinder("Flange fastener", (-.466,u,.15+v), .013,.020, graphite,"x",8)
            cylinder("Flange fastener", (.33+u,v,.750), .013,.019, graphite,"z",8)

    def cable_tray():
        housing("Cable bridge wall channel", .998,.22,.051, graphite)
        for z,mat in ((-.066,cyan),(0,steel),(.066,amber)):
            cylinder("Continuous color-coded cable", (0,-.165,z), .023, 1.0, mat, "x", 16)
        for x in (-.414,0,.414):
            box("Bridge saddle", (x,-.108,-.094), (.056,.184,.030), steel, bevel=.004)
            box("Cable retaining strap", (x,-.181,0), (.049,.037,.195), edge, bevel=.005)

    def wall_switch():
        housing("Switch back box", .34,.46,.092)
        box("Amber switch bezel", (0,-.099,0), (.270,.025,.335), yellow, bevel=.019)
        cylinder("Rotary switch socket", (0,-.117,-.02), .092,.025, graphite, "y")
        cylinder("Rotary dial", (0,-.143,-.02), .069,.034, steel, "y")
        lever = box("Indexed rotary grip", (0,-.152,-.02), (.031,.016,.110), graphite)
        lever.rotation_euler.y = -.41
        box("Standby lamp", (0,-.116,.116), (.10,.011,.028), amber, bevel=.003)
        face_bolts(.275,.383,-.088)

    def status_light():
        housing("Status light chassis", .54,.28,.105)
        box("Gasketed lens bank", (0,-.114,0), (.475,.047,.181), graphite)
        for x,mat in ((-.15,cyan),(0,amber),(.15,red)):
            box("Replaceable signal lens", (x,-.146,0), (.123,.028,.135), mat, bevel=.009)
        face_bolts(.458,.216,-.108)

    def coolant_tank():
        box("Coolant tank mounting plate", (0,0,.027), (.36,.36,.054), armor, bevel=.018)
        for x in (-.128,.128):
            for y in (-.128,.128):
                cylinder("Tank plate anchor", (x,y,.054), .019,.017, edge, vertices=8)
        cylinder("Lower armored collar", (0,0,.082), .162,.065, steel, vertices=32)
        cylinder("Glass sight sleeve", (0,0,.323), .147,.442, glass, vertices=48)
        cylinder("Coolant fill level", (0,0,.263), .119,.309, liquid, vertices=48)
        cylinder("Lit meniscus", (0,0,.416), .119,.007, mint, vertices=48)
        for i in range(4):
            theta = pi/4+i*pi/2
            cylinder("Vertical tie rod", (.153*cos(theta),.153*sin(theta),.322), .011,.50, edge, vertices=10)
        cylinder("Upper armored collar", (0,0,.561), .162,.059, steel, vertices=32)
        cylinder("Pressure cap", (0,0,.617), .108,.056, graphite, vertices=24)
        cylinder("Pressure cap indicator", (0,0,.651), .056,.018, cyan, vertices=24)

    def junction_box():
        box("Armored junction enclosure", (0,-.064,.028), (.44,.128,.304), armor, bevel=.021)
        box("Gasketed junction lid", (0,-.142,.028), (.357,.076,.247), steel, bevel=.014)
        mesh_part("Amber service warning", [(-.042,-.181,-.004),(.042,-.181,-.004),(0,-.181,.065)],
                  [(0,1,2)], [amber], [0])
        for x in (-.126,0,.126):
            cylinder("Bottom hex conduit gland", (x,-.068,-.149), .037,.053, graphite, vertices=6)
            cylinder("Gland captive ring", (x,-.068,-.172), .029,.016, edge, vertices=12)

    def data_terminal():
        housing("Terminal back mount", .48,.52,.114)
        hood = box("Canted armored display hood", (0,-.154,.083), (.421,.126,.259), steel, bevel=.015)
        hood.rotation_euler.x = -.13
        screen = box("Recessed data display", (0,-.217,.083), (.338,.016,.174), cyan, bevel=.009)
        screen.rotation_euler.x = -.13
        for i, width in enumerate((.207,.16,.112)):
            z = .106-i*.031
            line = box("Display telemetry trace", (-.044,-.227-(z-.083)*.13,z), (width,.004,.006), graphite, bevel=0)
            line.rotation_euler.x = -.13
        box("Keypad deck", (0,-.151,-.129), (.345,.103,.120), graphite)
        for row in range(2):
            for col in range(5):
                box("Service key", ((col-2)*.056,-.205,-.106-row*.046), (.037,.020,.026),
                    amber if col == 4 else edge, bevel=.004)

    return [
        ("L01_strip_light", strip_light), ("D02_wall_fan", wall_fan),
        ("P01_dual_fan", dual_fan), ("P02_coolant_pipe", coolant_pipe),
        ("P03_cable_tray", cable_tray), ("P04_wall_switch", wall_switch),
        ("P05_status_light", status_light), ("P06_coolant_tank", coolant_tank),
        ("P07_junction_box", junction_box), ("P08_data_terminal", data_terminal),
    ]
