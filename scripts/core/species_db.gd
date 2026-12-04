class_name SpeciesDB
extends RefCounted
## Loads every PoppleSpecies resource in data/species/. The importer (tools/import_popples.gd)
## writes those .tres files from data/species/seed_species.json and, when it exists,
## farm/popples-25/popples-25.json (copied to data/popples_25.json).

const SPECIES_DIR := "res://data/species/"

var _by_id: Dictionary = {}


func load_all(dir_path: String = SPECIES_DIR) -> int:
	_by_id.clear()
	# Exported builds list "x.tres.remap"; strip it so the same code works in editor and export.
	for file in DirAccess.get_files_at(dir_path):
		var f := String(file).trim_suffix(".remap")
		if not f.ends_with(".tres"):
			continue
		var res := load(dir_path + f)
		if res is PoppleSpecies:
			_by_id[(res as PoppleSpecies).id] = res
	return _by_id.size()


func has(id: StringName) -> bool:
	return _by_id.has(id)


func get_species(id: StringName) -> PoppleSpecies:
	return _by_id.get(id) as PoppleSpecies


func ids() -> Array:
	return _by_id.keys()


func add(s: PoppleSpecies) -> void:
	_by_id[s.id] = s
