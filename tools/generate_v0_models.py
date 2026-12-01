import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler

OUTPUT_DIR = os.path.abspath(
    os.path.join(os.path.dirname(__file__), "..", "assets", "models")
)
os.makedirs(OUTPUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_material(name, color, roughness=0.75, metallic=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = None
    for node in nt.nodes:
        if node.type == "BSDF_PRINCIPLED":
            bsdf = node
            break
    if bsdf is None:
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return mat


def set_flat_shading(obj):
    if obj.type != "MESH":
        return
    for p in obj.data.polygons:
        p.use_smooth = False


def add_part(name, bm_builder, material, location=(0, 0, 0), rotation=(0, 0, 0)):
    mesh = bpy.data.meshes.new(name + "_mesh")
    bm = bmesh.new()
    bm_builder(bm)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = location
    obj.rotation_euler = rotation
    if material is not None:
        obj.data.materials.append(material)
    set_flat_shading(obj)
    return obj


def bm_box(bm, sx, sy, sz, offset=(0, 0, 0)):
    mat = bpy.data.objects.new("tmp", None).matrix_world
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res["verts"]
    for v in verts:
        v.co.x = v.co.x * sx + offset[0]
        v.co.y = v.co.y * sy + offset[1]
        v.co.z = v.co.z * sz + offset[2]
    return verts


def bm_cone(bm, r1, r2, depth, segments=6, offset=(0, 0, 0)):
    res = bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=True,
        segments=segments,
        radius1=r1,
        radius2=r2,
        depth=depth,
    )
    for v in res["verts"]:
        v.co.x += offset[0]
        v.co.y += offset[1]
        v.co.z += offset[2]
    return res["verts"]


def join_and_export(objs, filename, origin_offset=(0, 0, 0)):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    active = bpy.context.view_layer.objects.active
    set_flat_shading(active)

    if origin_offset != (0, 0, 0):
        for v in active.data.vertices:
            v.co += Vector(origin_offset)
        active.data.update()

    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    filepath = os.path.join(OUTPUT_DIR, filename)
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
    )
    print(f"Exported: {filepath}")


# 1. helmet_knight.glb (pivot at bottom of neck, height ~0.34m)
def build_helmet_knight():
    clear_scene()
    steel = make_material("KnightSteel", (0.48, 0.53, 0.60), roughness=0.45, metallic=0.8)
    dark = make_material("VisorSlit", (0.06, 0.07, 0.10), roughness=0.9, metallic=0.1)
    objs = []
    # Main dome
    objs.append(
        add_part(
            "HelmetDome",
            lambda bm: bm_cone(bm, 0.17, 0.13, 0.28, segments=6, offset=(0, 0, 0.18)),
            steel,
        )
    )
    # Faceplate wedge
    objs.append(
        add_part(
            "Faceplate",
            lambda bm: bm_box(bm, 0.22, 0.18, 0.19, offset=(0, -0.06, 0.13)),
            steel,
        )
    )
    # Visor dark slit (-Y is forward in Blender -> +Z/-Z in Godot; we align -Y forward in Blender so glTF maps -Y to +Z or -Z cleanly)
    objs.append(
        add_part(
            "Visor",
            lambda bm: bm_box(bm, 0.18, 0.05, 0.04, offset=(0, -0.145, 0.17)),
            dark,
        )
    )
    # Crest ridge
    objs.append(
        add_part(
            "Crest",
            lambda bm: bm_box(bm, 0.04, 0.26, 0.06, offset=(0, 0.0, 0.32)),
            steel,
        )
    )
    join_and_export(objs, "helmet_knight.glb")


# 2. helmet_enemy.glb (horned dark steel + crimson crest)
def build_helmet_enemy():
    clear_scene()
    dark_steel = make_material("EnemySteel", (0.20, 0.22, 0.27), roughness=0.5, metallic=0.85)
    crimson = make_material("EnemyCrimson", (0.58, 0.10, 0.12), roughness=0.65, metallic=0.1)
    slit = make_material("EnemySlit", (0.04, 0.04, 0.05), roughness=0.9, metallic=0.0)
    objs = []
    objs.append(
        add_part(
            "EnemyDome",
            lambda bm: bm_cone(bm, 0.19, 0.12, 0.34, segments=6, offset=(0, 0, 0.19)),
            dark_steel,
        )
    )
    objs.append(
        add_part(
            "EnemyVisor",
            lambda bm: bm_box(bm, 0.20, 0.06, 0.04, offset=(0, -0.14, 0.16)),
            slit,
        )
    )
    # Horns
    objs.append(
        add_part(
            "HornL",
            lambda bm: bm_cone(bm, 0.05, 0.008, 0.24, segments=5, offset=(0, 0, 0.12)),
            dark_steel,
            location=(0.15, 0.0, 0.24),
            rotation=(0.2, 0.65, 0.0),
        )
    )
    objs.append(
        add_part(
            "HornR",
            lambda bm: bm_cone(bm, 0.05, 0.008, 0.24, segments=5, offset=(0, 0, 0.12)),
            dark_steel,
            location=(-0.15, 0.0, 0.24),
            rotation=(0.2, -0.65, 0.0),
        )
    )
    # Crimson plume
    objs.append(
        add_part(
            "Plume",
            lambda bm: bm_box(bm, 0.06, 0.32, 0.12, offset=(0, 0.04, 0.36)),
            crimson,
        )
    )
    join_and_export(objs, "helmet_enemy.glb")


# 3. torso_knight.glb (chestplate + pauldrons + tattered cloak, pivot at chest center)
def build_torso_knight():
    clear_scene()
    steel = make_material("KnightArmor", (0.42, 0.47, 0.55), roughness=0.45, metallic=0.75)
    cloth = make_material("CloakCloth", (0.18, 0.23, 0.32), roughness=0.85, metallic=0.0)
    leather = make_material("LeatherBelt", (0.26, 0.17, 0.11), roughness=0.8, metallic=0.0)
    objs = []
    # Chest
    objs.append(
        add_part("Chest", lambda bm: bm_box(bm, 0.44, 0.28, 0.52, offset=(0, 0, 0.04)), steel)
    )
    # Waist belt
    objs.append(
        add_part("Waist", lambda bm: bm_box(bm, 0.40, 0.26, 0.12, offset=(0, 0, -0.22)), leather)
    )
    # Pauldrons
    objs.append(
        add_part(
            "PauldronL",
            lambda bm: bm_cone(bm, 0.14, 0.08, 0.16, segments=5),
            steel,
            location=(0.27, 0.0, 0.22),
            rotation=(0.0, 0.35, 0.0),
        )
    )
    objs.append(
        add_part(
            "PauldronR",
            lambda bm: bm_cone(bm, 0.14, 0.08, 0.16, segments=5),
            steel,
            location=(-0.27, 0.0, 0.22),
            rotation=(0.0, -0.35, 0.0),
        )
    )
    # Tattered northern cloak (+Y is back)
    objs.append(
        add_part(
            "Cloak",
            lambda bm: bm_box(bm, 0.42, 0.05, 0.72, offset=(0, 0.18, -0.10)),
            cloth,
            rotation=(-0.18, 0.0, 0.0),
        )
    )
    join_and_export(objs, "torso_knight.glb")


# 4. torso_enemy.glb (heavy dark plate + fur collar)
def build_torso_enemy():
    clear_scene()
    dark = make_material("EnemyPlate", (0.17, 0.19, 0.24), roughness=0.5, metallic=0.8)
    fur = make_material("FurCollar", (0.28, 0.24, 0.22), roughness=0.95, metallic=0.0)
    cape = make_material("EnemyCape", (0.38, 0.09, 0.10), roughness=0.85, metallic=0.0)
    objs = []
    objs.append(
        add_part("EnemyChest", lambda bm: bm_box(bm, 0.54, 0.34, 0.58, offset=(0, 0, 0.04)), dark)
    )
    objs.append(
        add_part(
            "Fur",
            lambda bm: bm_cone(bm, 0.34, 0.24, 0.16, segments=7, offset=(0, 0, 0.31)),
            fur,
        )
    )
    objs.append(
        add_part(
            "ShoulderSpikeL",
            lambda bm: bm_cone(bm, 0.18, 0.05, 0.22, segments=5),
            dark,
            location=(0.34, 0.0, 0.24),
            rotation=(0.0, 0.5, 0.0),
        )
    )
    objs.append(
        add_part(
            "ShoulderSpikeR",
            lambda bm: bm_cone(bm, 0.18, 0.05, 0.22, segments=5),
            dark,
            location=(-0.34, 0.0, 0.24),
            rotation=(0.0, -0.5, 0.0),
        )
    )
    objs.append(
        add_part(
            "EnemyCape",
            lambda bm: bm_box(bm, 0.48, 0.05, 0.80, offset=(0, 0.22, -0.14)),
            cape,
            rotation=(-0.15, 0.0, 0.0),
        )
    )
    join_and_export(objs, "torso_enemy.glb")


# 5. limb_segment.glb (pivot at top joint, extends downward -Z in Blender -> -Y in Godot)
def build_limb_segment():
    clear_scene()
    steel = make_material("LimbSteel", (0.34, 0.37, 0.43), roughness=0.55, metallic=0.65)
    objs = [
        add_part(
            "Limb",
            lambda bm: bm_box(bm, 0.14, 0.14, 0.42, offset=(0, 0, -0.21)),
            steel,
        )
    ]
    join_and_export(objs, "limb_segment.glb")


# 6. sword_knight.glb (pivot at grip, blade extends +Z in Blender -> +Y in Godot, length ~1.15m)
def build_sword_knight():
    clear_scene()
    blade_mat = make_material("SwordBlade", (0.72, 0.77, 0.84), roughness=0.28, metallic=0.92)
    hilt_mat = make_material("SwordHilt", (0.32, 0.23, 0.14), roughness=0.75, metallic=0.35)
    objs = []
    # Grip
    objs.append(
        add_part("Grip", lambda bm: bm_box(bm, 0.045, 0.045, 0.20, offset=(0, 0, -0.02)), hilt_mat)
    )
    # Pommel
    objs.append(
        add_part("Pommel", lambda bm: bm_box(bm, 0.075, 0.075, 0.06, offset=(0, 0, -0.14)), hilt_mat)
    )
    # Crossguard
    objs.append(
        add_part("Guard", lambda bm: bm_box(bm, 0.28, 0.055, 0.045, offset=(0, 0, 0.10)), hilt_mat)
    )
    # Blade
    objs.append(
        add_part("Blade", lambda bm: bm_box(bm, 0.075, 0.026, 0.82, offset=(0, 0, 0.53)), blade_mat)
    )
    # Tip
    objs.append(
        add_part(
            "BladeTip",
            lambda bm: bm_cone(bm, 0.045, 0.004, 0.16, segments=4, offset=(0, 0, 1.02)),
            blade_mat,
        )
    )
    join_and_export(objs, "sword_knight.glb")


# 7. shield_knight.glb (pivot at inner handle, faces -Y in Blender)
def build_shield_knight():
    clear_scene()
    wood = make_material("ShieldWood", (0.28, 0.19, 0.12), roughness=0.82, metallic=0.05)
    rim = make_material("ShieldSteel", (0.48, 0.52, 0.58), roughness=0.45, metallic=0.8)
    objs = []
    objs.append(
        add_part("ShieldBody", lambda bm: bm_box(bm, 0.48, 0.06, 0.68, offset=(0, -0.04, 0.0)), wood)
    )
    objs.append(
        add_part("ShieldRimTop", lambda bm: bm_box(bm, 0.52, 0.08, 0.07, offset=(0, -0.04, 0.34)), rim)
    )
    objs.append(
        add_part("ShieldBoss", lambda bm: bm_cone(bm, 0.11, 0.04, 0.08, segments=6), rim, location=(0, -0.08, 0.04), rotation=(math.pi / 2, 0, 0))
    )
    join_and_export(objs, "shield_knight.glb")


# 8. greataxe_enemy.glb (pivot at grip, extends +Z in Blender, ~1.65m)
def build_greataxe_enemy():
    clear_scene()
    haft = make_material("AxeHaft", (0.22, 0.15, 0.10), roughness=0.85, metallic=0.05)
    iron = make_material("AxeIron", (0.30, 0.33, 0.38), roughness=0.42, metallic=0.88)
    edge = make_material("AxeEdge", (0.64, 0.68, 0.74), roughness=0.25, metallic=0.95)
    objs = []
    objs.append(
        add_part("Haft", lambda bm: bm_box(bm, 0.06, 0.06, 1.55, offset=(0, 0, 0.62)), haft)
    )
    objs.append(
        add_part("AxeHeadCore", lambda bm: bm_box(bm, 0.24, 0.08, 0.32, offset=(0.10, 0, 1.24)), iron)
    )
    objs.append(
        add_part("AxeBladeFront", lambda bm: bm_box(bm, 0.26, 0.04, 0.54, offset=(0.24, 0, 1.25)), edge)
    )
    objs.append(
        add_part("AxeBackSpike", lambda bm: bm_cone(bm, 0.06, 0.008, 0.22, segments=4), iron, location=(-0.14, 0, 1.26), rotation=(0, math.pi / 2, 0))
    )
    join_and_export(objs, "greataxe_enemy.glb")


# 9. torch_belt.glb (pivot at handle base, extends +Z)
def build_torch_belt():
    clear_scene()
    wood = make_material("TorchWood", (0.28, 0.18, 0.10), roughness=0.9, metallic=0.0)
    iron = make_material("TorchIron", (0.18, 0.18, 0.20), roughness=0.5, metallic=0.8)
    ember = make_material("TorchEmber", (0.95, 0.45, 0.10), roughness=0.4, metallic=0.0)
    objs = []
    objs.append(add_part("Stick", lambda bm: bm_box(bm, 0.05, 0.05, 0.40, offset=(0, 0, 0.16)), wood))
    objs.append(add_part("Cage", lambda bm: bm_cone(bm, 0.07, 0.10, 0.12, segments=6, offset=(0, 0, 0.38)), iron))
    objs.append(add_part("Coal", lambda bm: bm_box(bm, 0.09, 0.09, 0.10, offset=(0, 0, 0.43)), ember))
    join_and_export(objs, "torch_belt.glb")


# 10. pine_tree.glb (height ~5.5m, pivot at bottom)
def build_pine_tree():
    clear_scene()
    trunk = make_material("PineTrunk", (0.22, 0.14, 0.09), roughness=0.92, metallic=0.0)
    needles = make_material("PineNeedles", (0.11, 0.21, 0.16), roughness=0.88, metallic=0.0)
    snow = make_material("PineSnow", (0.82, 0.87, 0.94), roughness=0.85, metallic=0.0)
    objs = []
    objs.append(add_part("Trunk", lambda bm: bm_cone(bm, 0.34, 0.20, 1.6, segments=6, offset=(0, 0, 0.8)), trunk))
    tiers = [
        (1.65, 0.18, 1.8, 2.0),
        (1.35, 0.14, 1.6, 3.1),
        (1.00, 0.10, 1.4, 4.1),
        (0.65, 0.02, 1.2, 5.0),
    ]
    for i, (r1, r2, d, z) in enumerate(tiers):
        objs.append(add_part(f"Tier{i}", lambda bm, r1=r1, r2=r2, d=d, z=z: bm_cone(bm, r1, r2, d, segments=7, offset=(0, 0, z)), needles))
        objs.append(add_part(f"SnowCap{i}", lambda bm, r1=r1, r2=r2, d=d, z=z: bm_cone(bm, r1 * 0.92, r2, d * 0.45, segments=7, offset=(0, 0, z + d * 0.28)), snow))
    join_and_export(objs, "pine_tree.glb")


# 11. ruin_pillar.glb (height ~4.2m, pivot at base)
def build_ruin_pillar():
    clear_scene()
    stone = make_material("RuinStone", (0.28, 0.30, 0.35), roughness=0.88, metallic=0.05)
    snow = make_material("RuinSnow", (0.80, 0.86, 0.93), roughness=0.85, metallic=0.0)
    objs = []
    objs.append(add_part("Plinth", lambda bm: bm_box(bm, 1.35, 1.35, 0.45, offset=(0, 0, 0.225)), stone))
    objs.append(add_part("Shaft", lambda bm: bm_cone(bm, 0.50, 0.44, 3.4, segments=8, offset=(0, 0, 2.15)), stone))
    objs.append(add_part("Capital", lambda bm: bm_box(bm, 1.22, 1.22, 0.36, offset=(0, 0, 4.0)), stone))
    objs.append(add_part("SnowTop", lambda bm: bm_box(bm, 1.12, 1.12, 0.10, offset=(0, 0, 4.22)), snow))
    join_and_export(objs, "ruin_pillar.glb")


# 12. ruin_arch.glb (width ~4.5m, height ~4.0m, pivot at center base)
def build_ruin_arch():
    clear_scene()
    stone = make_material("ArchStone", (0.26, 0.28, 0.33), roughness=0.9, metallic=0.05)
    snow = make_material("ArchSnow", (0.80, 0.85, 0.93), roughness=0.85, metallic=0.0)
    objs = []
    objs.append(add_part("ColL", lambda bm: bm_box(bm, 0.95, 0.95, 3.3, offset=(-1.75, 0, 1.65)), stone))
    objs.append(add_part("ColR", lambda bm: bm_box(bm, 0.95, 0.95, 3.3, offset=(1.75, 0, 1.65)), stone))
    objs.append(add_part("Lintel", lambda bm: bm_box(bm, 4.6, 1.05, 0.85, offset=(0, 0, 3.65)), stone))
    objs.append(add_part("ArchSnow", lambda bm: bm_box(bm, 4.4, 0.95, 0.14, offset=(0, 0, 4.14)), snow))
    join_and_export(objs, "ruin_arch.glb")


# 13. ash_altar.glb (octagonal base + brazier bowl, pivot at base)
def build_ash_altar():
    clear_scene()
    stone = make_material("AltarStone", (0.22, 0.23, 0.27), roughness=0.85, metallic=0.1)
    ash = make_material("AltarAsh", (0.95, 0.48, 0.12), roughness=0.5, metallic=0.0)
    objs = []
    objs.append(add_part("Step1", lambda bm: bm_cone(bm, 1.25, 1.15, 0.28, segments=8, offset=(0, 0, 0.14)), stone))
    objs.append(add_part("Pedestal", lambda bm: bm_cone(bm, 0.65, 0.55, 0.90, segments=8, offset=(0, 0, 0.72)), stone))
    objs.append(add_part("Bowl", lambda bm: bm_cone(bm, 0.50, 0.75, 0.35, segments=8, offset=(0, 0, 1.32)), stone))
    objs.append(add_part("Embers", lambda bm: bm_cone(bm, 0.56, 0.20, 0.18, segments=6, offset=(0, 0, 1.48)), ash))
    join_and_export(objs, "ash_altar.glb")


if __name__ == "__main__":
    build_helmet_knight()
    build_helmet_enemy()
    build_torso_knight()
    build_torso_enemy()
    build_limb_segment()
    build_sword_knight()
    build_shield_knight()
    build_greataxe_enemy()
    build_torch_belt()
    build_pine_tree()
    build_ruin_pillar()
    build_ruin_arch()
    build_ash_altar()
    print("ALL_MODELS_GENERATED_OK")
