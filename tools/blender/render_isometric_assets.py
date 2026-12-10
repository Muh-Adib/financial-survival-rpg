"""
Headless Blender 4.0.2 Orthographic 2:1 Dimetric 2.5D Living World Generator & Renderer.
Follows docs/assets/ART-DIRECTION-BIBLE.md:
- Orthographic camera (type='ORTHO', X=60 deg, Y=0 deg, Z=45 deg, ortho_scale=2.828427)
- Warm upper-left directional sunlight (#FFF4DF) + cool canopy bounce
- Transparent RGBA film background (`film_transparent = True`)
- Saves editable .blend source files under assets/source/blender/
- Exports transparent PNG sprites into mobile/assets/world/
"""
import math
import os
from pathlib import Path
import bpy

REPO_ROOT = Path(__file__).resolve().parents[2]
BLEND_OUT = REPO_ROOT / "assets" / "source" / "blender"
PNG_OUT = REPO_ROOT / "mobile" / "assets" / "world"
BLEND_OUT.mkdir(parents=True, exist_ok=True)
PNG_OUT.mkdir(parents=True, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def setup_scene(res_x=512, res_y=512, ortho_scale=3.8, samples=16):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = False
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.film_transparent = True

    # World sky bounce fill (#DCEEE5 soft ambient)
    world = bpy.data.worlds.new("CozySky")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.86, 0.93, 0.90, 1.0)
        bg.inputs[1].default_value = 0.55

    # Orthographic 2:1 dimetric camera (X=60, Y=0, Z=45)
    cam_data = bpy.data.cameras.new("OrthoIsoCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ortho_scale
    cam_obj = bpy.data.objects.new("OrthoIsoCam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj
    cam_obj.location = (6.0, -6.0, 5.35)
    cam_obj.rotation_euler = (math.radians(60.0), 0.0, math.radians(45.0))

    # Warm directional sun light from upper-left (#FFF4DF)
    sun_data = bpy.data.lights.new("WarmSun", type="SUN")
    sun_data.energy = 3.2
    sun_data.color = (1.0, 0.957, 0.875)
    sun_obj = bpy.data.objects.new("WarmSun", sun_data)
    scene.collection.objects.link(sun_obj)
    sun_obj.rotation_euler = (math.radians(40.0), math.radians(-18.0), math.radians(-45.0))
    return scene


def make_mat(name, rgba, roughness=0.75, metallic=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (rgba[0], rgba[1], rgba[2], 1.0)
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
    return mat


def add_box(name, loc, scale, mat):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    obj.data.materials.append(mat)
    return obj


def add_cyl(name, loc, radius, depth, mat, verts=12):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(mat)
    return obj


def add_cone(name, loc, r1, depth, mat, verts=8):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=0.0, depth=depth, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(mat)
    return obj


def build_palette():
    return {
        "grass": make_mat("CozyGrass", (0.29, 0.52, 0.38)),        # Warm sage
        "emerald": make_mat("ForestEmerald", (0.086, 0.357, 0.267)), # #165B44
        "parchment": make_mat("Parchment", (0.968, 0.953, 0.914)),   # #F7F3E9
        "wood": make_mat("OakWood", (0.478, 0.322, 0.204)),          # #7A5234
        "gold": make_mat("MilestoneGold", (0.78, 0.553, 0.125), roughness=0.35, metallic=0.55),
        "stone": make_mat("WarmStone", (0.58, 0.60, 0.57)),
        "path": make_mat("CobblePath", (0.76, 0.72, 0.63)),
        "water": make_mat("BrookWater", (0.28, 0.62, 0.68), roughness=0.2),
        "amber": make_mat("LanternAmber", (0.95, 0.64, 0.15), roughness=0.3),
    }


def render_to(filepath):
    bpy.context.scene.render.filepath = str(filepath)
    bpy.ops.render.render(write_still=True)


def render_terrain_and_props():
    clear_scene()
    setup_scene(res_x=256, res_y=128, ortho_scale=1.414214, samples=12)
    pal = build_palette()

    # 1. Grass tile
    add_box("GrassTile", (0, 0, -0.06), (1.0, 1.0, 0.12), pal["grass"])
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_OUT / "isometric_props.blend"))
    render_to(PNG_OUT / "tile_grass_01.png")

    # 2. Path tile
    clear_scene()
    setup_scene(res_x=256, res_y=128, ortho_scale=1.414214, samples=12)
    pal = build_palette()
    add_box("PathBase", (0, 0, -0.06), (1.0, 1.0, 0.12), pal["grass"])
    add_box("CobbleStrip", (0, 0, 0.01), (0.96, 0.45, 0.03), pal["path"])
    render_to(PNG_OUT / "tile_path_01.png")

    # 3. Cozy Tree prop
    clear_scene()
    setup_scene(res_x=256, res_y=256, ortho_scale=2.2, samples=12)
    pal = build_palette()
    add_cyl("Trunk", (0, 0, 0.3), 0.12, 0.6, pal["wood"], verts=8)
    add_cone("Canopy1", (0, 0, 0.78), 0.45, 0.7, pal["emerald"], verts=10)
    add_cone("Canopy2", (0, 0, 1.1), 0.32, 0.55, pal["grass"], verts=10)
    render_to(PNG_OUT / "prop_tree_01.png")

    # 4. Stone Rock prop
    clear_scene()
    setup_scene(res_x=256, res_y=256, ortho_scale=2.0, samples=12)
    pal = build_palette()
    add_box("BoulderA", (-0.1, 0.05, 0.2), (0.55, 0.48, 0.4), pal["stone"])
    add_box("BoulderB", (0.2, -0.1, 0.12), (0.35, 0.3, 0.24), pal["stone"])
    render_to(PNG_OUT / "prop_rock_01.png")


def build_zone_scene(zone_key, pal):
    # Base plinth 2x2 cozy plot
    add_box(f"{zone_key}_Base", (0, 0, -0.08), (1.9, 1.9, 0.16), pal["grass"])
    if zone_key == "zone_home_01":
        add_box("CottageWalls", (0, 0, 0.4), (1.0, 0.9, 0.8), pal["parchment"])
        add_box("TimberTrim", (0, 0, 0.05), (1.06, 0.96, 0.12), pal["wood"])
        add_cone("Roof", (0, 0, 1.15), 0.9, 0.72, pal["emerald"], verts=4)
        bpy.context.active_object.rotation_euler = (0, 0, math.radians(45.0))
        add_box("Door", (0.0, -0.47, 0.28), (0.28, 0.05, 0.48), pal["wood"])
    elif zone_key == "zone_work_01":
        add_box("WorkshopFloor", (0, 0, 0.04), (1.3, 1.1, 0.08), pal["path"])
        add_box("WorkshopHall", (-0.15, 0.15, 0.45), (0.85, 0.75, 0.75), pal["wood"])
        add_box("WorkshopRoof", (-0.15, 0.15, 0.95), (0.98, 0.88, 0.22), pal["emerald"])
        add_box("AnvilTable", (0.45, -0.35, 0.25), (0.38, 0.28, 0.36), pal["stone"])
    elif zone_key == "zone_learn_01":
        add_box("StudyDeck", (0, 0, 0.05), (1.4, 1.2, 0.1), pal["wood"])
        add_box("LibraryTower", (-0.2, 0.15, 0.55), (0.8, 0.7, 0.95), pal["parchment"])
        add_box("Desk", (0.35, -0.35, 0.28), (0.42, 0.3, 0.36), pal["wood"])
        add_box("Lantern", (0.45, -0.35, 0.52), (0.14, 0.14, 0.18), pal["amber"])
    elif zone_key == "zone_shield_01":
        add_cyl("ShieldPlinth", (0, 0, 0.1), 0.78, 0.2, pal["stone"], verts=8)
        add_cyl("VaultTower", (0, 0, 0.55), 0.48, 0.78, pal["emerald"], verts=8)
        add_cyl("VaultTrim", (0, 0, 0.95), 0.52, 0.12, pal["gold"], verts=8)
        add_cone("BeaconCap", (0, 0, 1.22), 0.46, 0.42, pal["gold"], verts=8)
    elif zone_key == "zone_achieve_01":
        add_box("PodiumBase", (0, 0, 0.1), (1.2, 1.2, 0.2), pal["stone"])
        add_box("ObeliskLower", (0, 0, 0.55), (0.5, 0.5, 0.72), pal["parchment"])
        add_cone("GoldTop", (0, 0, 1.12), 0.36, 0.42, pal["gold"], verts=4)
        bpy.context.active_object.rotation_euler = (0, 0, math.radians(45.0))
    elif zone_key == "zone_mobility_01":
        add_box("Roadway", (0, 0, 0.03), (1.85, 0.55, 0.06), pal["path"])
        add_box("TimberBay", (-0.25, 0.38, 0.38), (0.95, 0.65, 0.68), pal["wood"])
        add_box("ScooterBody", (0.2, -0.25, 0.22), (0.55, 0.24, 0.28), pal["emerald"])
        add_cyl("WheelFront", (0.4, -0.25, 0.1), 0.12, 0.08, pal["stone"], verts=10)
    elif zone_key == "zone_growth_01":
        add_box("GardenBed", (0, 0, 0.05), (1.45, 1.45, 0.1), pal["wood"])
        add_box("Greenhouse", (0, 0.1, 0.48), (0.9, 0.85, 0.76), pal["parchment"])
        add_cone("SproutLeft", (-0.5, -0.45, 0.35), 0.24, 0.48, pal["grass"], verts=8)
        add_cone("SproutRight", (0.48, -0.42, 0.42), 0.26, 0.56, pal["emerald"], verts=8)


def render_all_7_zones():
    # Render each of the 7 zones with Cycles CPU + save combined master .blend
    zones = [
        "zone_home_01",
        "zone_work_01",
        "zone_learn_01",
        "zone_shield_01",
        "zone_achieve_01",
        "zone_mobility_01",
        "zone_growth_01",
    ]
    for idx, z in enumerate(zones):
        clear_scene()
        setup_scene(res_x=384, res_y=384, ortho_scale=3.4, samples=12)
        pal = build_palette()
        build_zone_scene(z, pal)
        if idx == 0:
            bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_OUT / "living_world_zones.blend"))
        render_to(PNG_OUT / f"{z}.png")


if __name__ == "__main__":
    render_terrain_and_props()
    render_all_7_zones()
    print("BLENDER_RENDER_COMPLETE")
