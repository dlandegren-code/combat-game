extends Node
## Dev tool: what a Synty alpine pine's single surface carries besides UV1 — vertex colours and
## UV2 — which is how the pack's shader tells needles from trunk. Writes
## .summer/local/pine_probe.txt and quits.

const PATHS := ["res://assets/Synty/PolygonAlpine/Models/SM_Env_Pine_01.fbx",
	"res://assets/Synty/PolygonAlpine/Models/SM_Env_Pine_04.fbx",
	"res://assets/Synty/PolygonAlpine/Models/SM_Env_Bush_01.fbx"]


func _ready() -> void:
	var out: Array[String] = []
	for p in PATHS:
		var node := (load(p) as PackedScene).instantiate()
		for mi in node.find_children("*LOD0", "MeshInstance3D", true, false):
			var a: Array = (mi as MeshInstance3D).mesh.surface_get_arrays(0)
			var cols = a[Mesh.ARRAY_COLOR]
			var uv2 = a[Mesh.ARRAY_TEX_UV2]
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			out.append("%s %s verts=%d colors=%s uv2=%s" % [p.get_file(), mi.name, v.size(),
				str(cols.size()) if cols != null else "none", str(uv2.size()) if uv2 != null else "none"])
			# Bucket by colour and by UV2, with the UV1 range and the height range of each bucket.
			var buckets := {}
			for i in range(v.size()):
				var key := ""
				if cols != null and cols.size() == v.size():
					var c: Color = cols[i]
					key += "c(%.1f,%.1f,%.1f,%.1f)" % [c.r, c.g, c.b, c.a]
				if uv2 != null and uv2.size() == v.size():
					key += " uv2(%.1f,%.1f)" % [uv2[i].x, uv2[i].y]
				if not buckets.has(key):
					buckets[key] = [0, Vector2(9, 9), Vector2(-9, -9), 999.0, -999.0]
				var b: Array = buckets[key]
				b[0] += 1
				b[1] = Vector2(minf(b[1].x, uv[i].x), minf(b[1].y, uv[i].y))
				b[2] = Vector2(maxf(b[2].x, uv[i].x), maxf(b[2].y, uv[i].y))
				b[3] = minf(b[3], v[i].y)
				b[4] = maxf(b[4], v[i].y)
			var keys := buckets.keys()
			keys.sort()
			for k in keys.slice(0, 30):
				var b: Array = buckets[k]
				out.append("   %s n=%d uv %s..%s y %.2f..%.2f" % [k, b[0], b[1], b[2], b[3], b[4]])
			out.append("   (%d buckets)" % keys.size())
		node.free()
	var f := FileAccess.open("res://.summer/local/pine_probe.txt", FileAccess.WRITE)
	f.store_string("\n".join(out) + "\n")
	f.close()
	get_tree().quit()
