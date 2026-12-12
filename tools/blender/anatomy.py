# Corps anatomique des vignettes (D157) : le haut du corps du GOD MOGGER refait muscle par muscle en « metaballs »
# (volumes qui fusionnent comme de l'argile), calé sur le squelette du jeu et posé avec les mêmes rotations que les
# bras du jeu. La tête, le short, les jambes et les accessoires restent ceux du jeu.
# Chargé par exec() dans render_page_scenes.py (utilise LAST_POSE, TINTS, srgb, scene...).
import math

from mathutils import Matrix, Quaternion, Vector

# Un élément ellipsoïde isolé mesure f × rayon × taille (seuil 0,6) ; f dépend de la raideur (mesuré)
MB_F = ((2, 0.574), (3, 0.643), (4, 0.684), (6, 0.731), (8, 0.76), (12, 0.8))
STIFF = float(os.environ.get("MOG_MB_STIFF", "1.0"))  # multiplie les raideurs : muscles plus séparés


def mb_k(st):
    for (a, fa), (b, fb) in zip(MB_F, MB_F[1:]):
        if st <= b:
            t = max(0.0, (st - a) / (b - a))
            return 1.0 / (fa + (fb - fa) * t)
    return 1.0 / MB_F[-1][1]
REPLACED = ("UpperTorso", "UpperArm", "LowerArm", "Hand")


def _basis_q(x, y, z):
    """Quaternion d'un repère (axes x, y, z du monde)"""
    return Matrix((x.normalized(), y.normalized(), z.normalized())).transposed().to_quaternion()


def skin_material(name="AnatomySkin"):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    rgb = os.environ.get("MOG_SKIN_RGB")
    color = srgb(*[int(v) for v in rgb.split(",")]) if rgb else TINTS["Skin"]
    # Creux entre les muscles : occlusion locale qui assombrit et rougit la peau (comme une vraie peau)
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = float(os.environ.get("MOG_CAVITY_DIST", "0.35"))
    ao.samples = 16
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.3
    ramp.color_ramp.elements[0].color = (color[0] * 0.35, color[1] * 0.18, color[2] * 0.14, 1)
    ramp.color_ramp.elements[1].position = 0.97
    ramp.color_ramp.elements[1].color = color
    nt.links.new(ao.outputs["AO"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.42
    b.inputs["Subsurface Weight"].default_value = 0.15
    b.inputs["Subsurface Radius"].default_value = (1.0, 0.35, 0.2)
    b.inputs["Subsurface Scale"].default_value = 0.15
    oil = float(os.environ.get("MOG_OIL", "0.25"))
    b.inputs["Coat Weight"].default_value = oil
    b.inputs["Coat Roughness"].default_value = 0.18
    # Grain de peau très fin (pores), pour que la lumière accroche
    tex = nt.nodes.new("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value = 90.0
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.06
    nt.links.new(tex.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    return m


def anatomy(objs, stage="GodMogger", mass=1.0):
    """Construit le corps anatomique de la dernière pose (LAST_POSE), cache les pièces du jeu qu'il remplace"""
    P = LAST_POSE
    J, place = P["J"], P["place"]
    mb = bpy.data.metaballs.new(stage + "_Anatomy")
    mb.resolution = 0.08
    mb.render_resolution = float(os.environ.get("MOG_MB_RES", "0.035"))
    mb.threshold = 0.6
    holder = bpy.data.objects.new(stage + "_AnatomyMB", mb)
    scene.collection.objects.link(holder)
    m = mass

    B = P["base"]

    def el(seg, center, axes, q=None, stiff=2.0, local=False):
        """center : point du squelette (repère de J) ; local=True : relatif à l'origine du corps (tronc)"""
        M = place @ seg
        e = mb.elements.new()
        e.type = "ELLIPSOID"
        e.co = M @ (B + Vector(center) if local else Vector(center))
        st = min(12.0, stiff * STIFF)
        e.radius = mb_k(st)
        e.size_x, e.size_y, e.size_z = axes
        e.stiffness = st
        e.rotation = M.to_quaternion() @ (q or Quaternion())

    def along(d):
        return Vector((0, 0, 1)).rotation_difference(Vector(d).normalized())

    I = Matrix.Identity(4)

    def tel(center, axes, q=None, stiff=2.0):
        el(I, center, axes, q, stiff, local=True)
    # ------------------------------------------------------------------ tronc (repos : face vers -Y, gauche = +X)
    tel((0, 0.05, 5.4), (1.6 * m, 0.92 * m, 1.2))  # cage thoracique (en retrait : les pectoraux ressortent)
    tel((0, 0.5, 5.3), (1.5 * m, 0.62 * m, 1.2))  # dos
    tel((0, -0.05, 4.15), (1.22 * m, 0.85 * m, 0.95))  # ventre
    tel((0, -0.05, 3.55), (1.42 * m, 0.88 * m, 0.42))  # taille (sous le short)
    tel((0, 0.15, 6.7), (0.6, 0.55, 0.85))  # cou (la tête est remontée, voir plus bas)
    for s in (1, -1):
        # Pectoraux : grosse plaque qui avance, bord inférieur net, sillon au milieu ; haut de la poitrine
        tel((s * 0.98, -1.0, 5.72), (1.0 * m, 0.55 * m, 0.66 * m), Quaternion((0, 1, 0), math.radians(s * -12)), 3.0)
        tel((s * 0.5, -1.1, 5.55), (0.45 * m, 0.42 * m, 0.48 * m), None, 3.0)
        tel((s * 0.95, -0.85, 6.15), (0.85 * m, 0.4 * m, 0.35 * m), None, 2.5)
        # Abdominaux : trois rangées de deux pavés, séparés par la ligne blanche, puis le bas du ventre en V
        for k, z in enumerate((4.98, 4.5, 4.02)):
            tel((s * 0.36, -0.95 - 0.02 * k, z), (0.3 * m, 0.22 * m, 0.21 * m), None, 3.0)
        tel((s * 0.3, -0.9, 3.6), (0.28 * m, 0.2 * m, 0.25), None, 2.6)
        # Dentelé (doigts sur les côtes), obliques, dorsaux en V, trapèzes
        for k, z in enumerate((5.05, 4.78, 4.51)):
            tel((s * (1.36 + 0.03 * k), -0.68, z), (0.17 * m, 0.07 * m, 0.08 * m),
                Quaternion((0, 1, 0), math.radians(s * 25)), 2.2)
        tel((s * 1.2, -0.5, 4.05), (0.42 * m, 0.45 * m, 0.6), None, 2.0)
        tel((s * 1.7, 0.2, 5.2), (0.55 * m, 0.75 * m, 1.0), None, 2.0)
        tel((s * 0.85, 0.25, 6.3), (0.85 * m, 0.55 * m, 0.38 * m), Quaternion((0, 1, 0), math.radians(s * 24)), 2.2)
    # ---------------------------------------------------------------------------------------------- bras
    for side, s in (("Left", 1), ("Right", -1)):
        upper, fore, hand = P[side]
        S, E, W = J(side + "Shoulder"), J(side + "Elbow"), J(side + "Wrist")
        bone = E - S
        q = along(bone)
        mid = (S + E) / 2
        # Deltoïde : calotte ronde séparée du bras, faisceau avant
        el(upper, S + Vector((s * 0.5, 0, 0.3)), (0.78 * m, 0.85 * m, 0.7 * m), None, 3.0)
        el(upper, S + Vector((s * 0.32, -0.5, 0.1)), (0.48 * m, 0.38 * m, 0.5 * m), None, 3.0)
        # Biceps (boule en pic devant), triceps (derrière), brachial (côté), coude creusé
        el(upper, mid + bone * 0.12 + Vector((0, -0.55, 0)), (0.75 * m, 0.72 * m, 0.8 * m), q, 4.0)
        el(upper, mid + Vector((0, 0.5, 0)) - bone * 0.05, (0.65 * m, 0.6 * m, 0.95 * m), q, 3.0)
        el(upper, mid + bone * 0.25 + Vector((s * 0.45, 0, 0)), (0.35 * m, 0.4 * m, 0.5 * m), q, 3.0)
        el(upper, E, (0.3, 0.3, 0.3), None, 2.5)
        # Avant-bras : long supinateur bombé côté pouce, fléchisseurs, extenseurs, poignet fin
        fb = W - E
        qf = along(fb)
        el(fore, E + fb * 0.22 + Vector((s * 0.22, -0.2, 0)), (0.6 * m, 0.5 * m, 0.75), qf, 3.0)
        el(fore, E + fb * 0.32 + Vector((-s * 0.1, -0.15, 0)), (0.55 * m, 0.5 * m, 0.75), qf, 3.0)
        el(fore, E + fb * 0.3 + Vector((0, 0.25, 0)), (0.55 * m, 0.5 * m, 0.75), qf, 3.0)
        el(fore, W - fb * 0.05, (0.38, 0.32, 0.3), qf, 2.2)
        # Poing : paume, quatre jointures, doigts repliés, pouce qui passe devant
        a = fb.normalized()
        n = Vector((-s, 0, 0))  # la paume regarde le corps
        lat = a.cross(n).normalized()
        h = 1.3  # poing à l'échelle de ces bras
        F = W + a * 0.48 * h
        qh = _basis_q(lat, n, a)
        el(hand, F, (0.4 * h, 0.3 * h, 0.36 * h), qh, 2.2)
        for t in (-0.27, -0.09, 0.09, 0.27):
            el(hand, F + (a * 0.3 + lat * t - n * 0.02) * h, (0.15 * h, 0.15 * h, 0.15 * h), None, 3.0)
            el(hand, F + (a * 0.16 + lat * t + n * 0.22) * h, (0.13 * h, 0.13 * h, 0.15 * h), None, 3.0)
        el(hand, F + (a * 0.02 + n * 0.3 - lat * 0.12) * h, (0.32 * h, 0.13 * h, 0.13 * h), qh, 2.6)
        el(hand, F + (-a * 0.2 - lat * 0.36 + n * 0.12) * h, (0.16 * h, 0.16 * h, 0.24 * h), qh, 2.4)  # pouce
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(holder.evaluated_get(dg))
    bpy.data.objects.remove(holder, do_unlink=True)
    body = bpy.data.objects.new(stage + "_Anatomy", me)
    scene.collection.objects.link(body)
    for p_ in me.polygons:
        p_.use_smooth = True
    me.materials.append(skin_material())
    # Les pièces du jeu remplacées sont cachées (on les garde pour les points de prise de la barre)
    for o in objs:
        part = part_of(o.name.split(".")[0], stage)
        if o.name.startswith(stage + "_") and "__" not in o.name and any(part.endswith(r) for r in REPLACED):
            o.hide_render = True
            o.hide_viewport = True
    # La tête du jeu est posée très bas (menton dans la poitrine) : on la remonte au-dessus des trapèzes
    lift = Matrix.Translation(place.to_3x3() @ Vector((0, 0, float(os.environ.get("MOG_HEAD_LIFT", "0.95")))))
    for o in objs:
        if o.name.startswith(stage + "_") and part_of(o.name.split(".")[0], stage) == "Head":
            o.matrix_world = lift @ o.matrix_world
    objs.append(body)
    return body
