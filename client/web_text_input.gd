class_name WebTextInput
extends RefCounted
## A real HTML text input laid invisibly over a field that the game draws itself.
## Phones only show their on-screen keyboard for real inputs that the user taps directly,
## so the tap has to land on this element and not on the game canvas.
## The game keeps drawing the text; this class only reports what was typed.

signal changed(value: String)
signal submitted

const ELEMENT_ID := "nutsen-name"

var _on_input: JavaScriptObject
var _on_enter: JavaScriptObject
var _last_layout: String = ""
var _visible: bool = true


static func is_available() -> bool:
	return OS.has_feature("web")


func create(initial: String, max_length: int) -> void:
	if not is_available():
		return
	_on_input = JavaScriptBridge.create_callback(func(args: Array) -> void: changed.emit(str(args[0])))
	_on_enter = JavaScriptBridge.create_callback(func(_args: Array) -> void: submitted.emit())
	var window := JavaScriptBridge.get_interface("window")
	window.set("nutsenNameInput", _on_input)
	window.set("nutsenNameEnter", _on_enter)
	JavaScriptBridge.eval("""
		(function () {
			var old = document.getElementById('%s');
			if (old) old.remove();
			var el = document.createElement('input');
			el.id = '%s';
			el.type = 'text';
			el.value = %s;
			el.maxLength = %d;
			el.autocomplete = 'off';
			el.autocapitalize = 'words';
			el.spellcheck = false;
			el.setAttribute('enterkeyhint', 'go');
			el.setAttribute('aria-label', 'Your name');
			Object.assign(el.style, {
				position: 'fixed', zIndex: '10', background: 'transparent', border: '0',
				outline: '0', padding: '0', margin: '0', color: 'transparent',
				webkitTextFillColor: 'transparent', caretColor: 'transparent', fontSize: '16px'
			});
			el.addEventListener('input', function () { window.nutsenNameInput(el.value); });
			el.addEventListener('keydown', function (e) {
				if (e.key === 'Enter') { e.preventDefault(); window.nutsenNameEnter(); }
			});
			document.body.appendChild(el);
		})();
	""" % [ELEMENT_ID, ELEMENT_ID, JSON.stringify(initial), max_length])


## Moves the element over `field` (design units); `area` is the size of the whole game view in design units.
func place(field: Rect2, area: Vector2) -> void:
	if not is_available():
		return
	var layout := "%s|%s" % [field, area]
	if layout == _last_layout:
		return
	_last_layout = layout
	JavaScriptBridge.eval("""
		(function () {
			var c = document.getElementById('canvas'), el = document.getElementById('%s');
			if (!c || !el) return;
			var r = c.getBoundingClientRect(), s = r.width / %f;
			el.style.left = (r.left + %f * s) + 'px';
			el.style.top = (r.top + %f * s) + 'px';
			el.style.width = (%f * s) + 'px';
			el.style.height = (%f * s) + 'px';
		})();
	""" % [ELEMENT_ID, area.x, field.position.x, field.position.y, field.size.x, field.size.y])


func set_visible(visible: bool) -> void:
	if not is_available() or visible == _visible:
		return
	_visible = visible
	JavaScriptBridge.eval("var e = document.getElementById('%s'); if (e) e.style.display = '%s';" % [ELEMENT_ID, "block" if visible else "none"])


func set_value(value: String) -> void:
	if is_available():
		JavaScriptBridge.eval("var e = document.getElementById('%s'); if (e) e.value = %s;" % [ELEMENT_ID, JSON.stringify(value)])


## Focuses the input. Only phones refuse this without a tap, so it is used for desktop browsers.
func focus_if_pointer_is_fine() -> void:
	if is_available():
		JavaScriptBridge.eval("var e = document.getElementById('%s'); if (e && !window.matchMedia('(pointer: coarse)').matches) e.focus();" % ELEMENT_ID)


func destroy() -> void:
	if is_available():
		JavaScriptBridge.eval("var e = document.getElementById('%s'); if (e) e.remove();" % ELEMENT_ID)
