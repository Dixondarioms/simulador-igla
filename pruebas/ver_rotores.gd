extends SceneTree
## Control de los rotores de datos/modelos.json: al girar cada rotor, el
## centro de sus palas no se debe mover (si se mueve, el pivote esta mal y
## el rotor daria vueltas alrededor del fuselaje).
##   Godot --headless --path . -s pruebas/ver_rotores.gd

const Modelos := preload("res://scripts/modelos.gd")

func _initialize() -> void:
	var datos: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://datos/modelos.json"))
	var mal := 0
	for id in datos:
		if str(id).begins_with("_") or not datos[id].has("rotores"):
			continue
		var d: Dictionary = datos[id]
		var av := Modelos.aeronave(str(d["archivo"]), float(d.get("giro_deg", 0)), float(d["longitud_m"]), d.get("excluir", []), d["rotores"])
		if av == null:
			print(id, ": no se pudo cargar")
			continue
		for r in av.get_meta("rotores", []):
			var bis: Node3D = r[0]
			var antes := Modelos.transform_hasta(bis, av) * Modelos.caja_de(bis).get_center()
			bis.rotate(r[1], 1.0)
			var despues := Modelos.transform_hasta(bis, av) * Modelos.caja_de(bis).get_center()
			var eje_avion := (Modelos.transform_hasta(bis.get_parent(), av).basis * (r[1] as Vector3)).normalized()
			var corrimiento := antes.distance_to(despues)
			var ok := corrimiento < float(d["longitud_m"]) * 0.03
			if not ok:
				mal += 1
			print("%-8s %-22s eje en el avion %s  corrimiento %.2f m  %s" % [id, bis.name, eje_avion.snapped(Vector3.ONE * 0.01), corrimiento, "OK" if ok else "MAL"])
		av.free()
	print("rotores mal: ", mal)
	quit()
