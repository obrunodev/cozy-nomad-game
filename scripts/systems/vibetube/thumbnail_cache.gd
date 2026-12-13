class_name ThumbnailCache
extends RefCounted
## Captura miniaturas reais 256x144 (RGB8) em disco com limpeza LRU e cache de ImageTexture em RAM.
## Em modo headless retorna "" imediatamente sem tocar na GPU/Viewport.

const DEFAULT_DIR: String = "user://thumbnails"
const THUMB_WIDTH: int = 256
const THUMB_HEIGHT: int = 144
const JPG_QUALITY: float = 0.80
const MAX_DISK_THUMBNAILS: int = 40
const MAX_MEMORY_TEXTURES: int = 16

static var _tex_cache: Dictionary[String, ImageTexture] = {}
static var _tex_lru: Array[String] = []


static func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


## Captura o quadro atual do Viewport, redimensiona para 256x144 e grava JPG com limite LRU em disco.
static func capture_viewport_thumbnail(
	viewport: Viewport,
	clip_id: StringName,
	keep_paths: Array[String] = [],
	base_dir: String = DEFAULT_DIR
) -> String:
	if is_headless() or viewport == null or clip_id.is_empty():
		return ""
	var vp_tex: ViewportTexture = viewport.get_texture()
	if vp_tex == null:
		return ""
	var img: Image = vp_tex.get_image()
	if img == null or img.is_empty():
		return ""
	return save_image_thumbnail(img, clip_id, keep_paths, base_dir)


## Redimensiona e grava qualquer Image válida como miniatura JPG 256x144 (testável sem Viewport).
static func save_image_thumbnail(
	source_img: Image,
	clip_id: StringName,
	keep_paths: Array[String] = [],
	base_dir: String = DEFAULT_DIR
) -> String:
	if source_img == null or source_img.is_empty() or clip_id.is_empty():
		return ""
	var img: Image = source_img.duplicate() as Image
	if img == null or img.is_empty():
		return ""
	if img.get_format() != Image.FORMAT_RGB8:
		img.convert(Image.FORMAT_RGB8)
	if img.get_width() != THUMB_WIDTH or img.get_height() != THUMB_HEIGHT:
		img.resize(THUMB_WIDTH, THUMB_HEIGHT, Image.INTERPOLATE_BILINEAR)

	var abs_dir: String = ProjectSettings.globalize_path(base_dir)
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(abs_dir)
	if mk_err != OK and mk_err != ERR_ALREADY_EXISTS:
		return ""

	var safe_name: String = String(clip_id).validate_filename()
	if safe_name.is_empty():
		safe_name = "clip_%d" % Time.get_ticks_usec()
	var user_path: String = base_dir.path_join(safe_name + ".jpg")
	var abs_path: String = ProjectSettings.globalize_path(user_path)

	var save_err: Error = img.save_jpg(abs_path, JPG_QUALITY)
	if save_err != OK:
		return ""

	var all_keep: Array[String] = []
	for p: String in keep_paths:
		if not p.is_empty() and not all_keep.has(p):
			all_keep.append(p)
	if not all_keep.has(user_path):
		all_keep.append(user_path)
	prune_disk_thumbnails(all_keep, base_dir, MAX_DISK_THUMBNAILS)

	invalidate_texture(user_path)
	return user_path


## Retorna ImageTexture do cache LRU em RAM (máx. 16 texturas carregadas); retorna null em erro/ausência.
static func get_texture(path: String) -> ImageTexture:
	if path.is_empty() or not is_valid_thumbnail_path(path):
		return null
	if _tex_cache.has(path):
		_tex_lru.erase(path)
		_tex_lru.append(path)
		return _tex_cache[path]

	if not FileAccess.file_exists(path):
		return null
	var img := Image.new()
	var err: Error = img.load(ProjectSettings.globalize_path(path))
	if err != OK or img.is_empty():
		return null

	var tex: ImageTexture = ImageTexture.create_from_image(img)
	if tex == null:
		return null

	_tex_cache[path] = tex
	_tex_lru.append(path)
	while _tex_lru.size() > MAX_MEMORY_TEXTURES:
		var evict_path: String = _tex_lru.pop_front()
		_tex_cache.erase(evict_path)
	return tex


static func invalidate_texture(path: String) -> void:
	_tex_cache.erase(path)
	_tex_lru.erase(path)


static func clear_memory_cache() -> void:
	_tex_cache.clear()
	_tex_lru.clear()


static func is_valid_thumbnail_path(path: String) -> bool:
	if path.is_empty() or path.length() > 260:
		return false
	if path.begins_with("data:") or path.contains(";base64,"):
		return false
	return path.begins_with("user://") or path.begins_with("res://")


## Remove miniaturas excedentes em disco (prioriza órfãs e arquivos mais antigos) respeitando max_files.
static func prune_disk_thumbnails(
	keep_paths: Array[String],
	base_dir: String = DEFAULT_DIR,
	max_files: int = MAX_DISK_THUMBNAILS
) -> int:
	var limit: int = maxi(1, max_files)
	var abs_dir: String = ProjectSettings.globalize_path(base_dir)
	var dir: DirAccess = DirAccess.open(abs_dir)
	if dir == null:
		return 0

	var entries: Array[Dictionary] = []
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir() and (fname.ends_with(".jpg") or fname.ends_with(".png")):
			var full_user: String = base_dir.path_join(fname)
			var full_abs: String = abs_dir.path_join(fname)
			var mtime: int = FileAccess.get_modified_time(full_abs)
			var is_kept: bool = keep_paths.has(full_user)
			entries.append({
				"user_path": full_user,
				"abs_path": full_abs,
				"mtime": mtime,
				"kept": is_kept,
				"name": fname,
			})
		fname = dir.get_next()
	dir.list_dir_end()

	if entries.size() <= limit:
		return 0

	# Remove primeiro arquivos órfãos (kept == false), do mais antigo para o mais novo
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ka: bool = bool(a["kept"])
		var kb: bool = bool(b["kept"])
		if ka != kb:
			return not ka
		var ma: int = int(a["mtime"])
		var mb: int = int(b["mtime"])
		if ma != mb:
			return ma < mb
		return String(a["name"]) < String(b["name"])
	)

	var removed: int = 0
	var remaining: int = entries.size()
	for item: Dictionary in entries:
		if remaining <= limit:
			break
		var abs_p: String = String(item["abs_path"])
		var usr_p: String = String(item["user_path"])
		if DirAccess.remove_absolute(abs_p) == OK:
			invalidate_texture(usr_p)
			removed += 1
			remaining -= 1
	return removed
