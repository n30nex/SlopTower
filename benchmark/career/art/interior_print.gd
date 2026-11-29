extends RefCounted
## An original ink fallback for clean source checkouts before texture import.
## It is rasterized once and shared when a site's authored PNG is unavailable.
const RAIL_PRINT := """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 768 256" width="768" height="256">
<path fill="#f0d69f" d="M0 0h768v256H0z"/>
<circle cx="536" cy="64" r="48" fill="#de8358"/>
<path fill="#a0b9b1" d="M0 108L66 66l53 25 66-51 91 60 65-39 76 32 77-53 86 58 71-36 117 54v103H0z"/>
<path fill="#647f82" d="M0 110h39V77h19v33h18V65h9v-8h5v8h9v43h22V83h31v27h32V90h13v-9h11v28h33V76h17v33h35V93h11v17h36V87h18v22h49V89h19v19h38V74h18v34h52V88h28v20h30V80h22v27h31V69h16v38h30V96h15v14h27V82h25v29h29v-5h24v51H0z"/>
<path fill="#bed1c7" d="M0 160q98-18 194 14t177 0 172 9 225-19v92H0z"/>
<path fill="#5a8f91" d="M0 180q118-12 216 13t191 0 153 8 208-13v68H0z"/>
<g fill="#476e76"><path d="M0 214l133-5-61 8H0zm264 9 144-6-78 9zm274-17 189-8-70 10z"/></g>
<path d="M0 139h768v14H0z" fill="#794c3c"/>
<path fill="#284953" fill-rule="evenodd" d="M0 149h768v72h-22v-23c0-46-71-46-71 0v23h-23v-23c0-46-71-46-71 0v23h-22v-23c0-46-71-46-71 0v23h-22v-23c0-46-71-46-71 0v23h-22v-23c0-46-71-46-71 0v23h-22v-23c0-46-71-46-71 0v23h-22v-23c0-46-71-46-71 0v23h-22v-23c0-46-71-46-71 0v23H0z"/>
<path fill="#293e43" d="M110 130h487v8H110z"/>
<g fill="#c78643" stroke="#654e3e" stroke-width="3"><path d="M121 117q0-8 8-8h98q6 0 6 8v12H121z"/><path d="M241 117q0-8 8-8h94q6 0 6 8v12H241z"/><path d="M357 117q0-8 8-8h94q6 0 6 8v12H357z"/><path d="M474 117q0-10 11-10h73q19 0 36 19l3 5H474z"/></g>
<g fill="#ffe4a5"><path d="M130 114h19v7h-19zm24 0h19v7h-19zm24 0h19v7h-19zm24 0h19v7h-19zm47 0h18v7h-18zm24 0h18v7h-18zm24 0h18v7h-18zm24 0h18v7h-18zm45 0h19v7h-19zm24 0h19v7h-19zm24 0h19v7h-19zm24 0h18v7h-18zm47-1h18v7h-18zm24 0h19v7h-19zm28-1h17l10 8h-27z"/></g>
<path fill="#f8c36f" d="M121 124h462l5 3H121z"/>
<path fill="#233f47" d="M0 243q89-15 161 0t154 2l38 11H0zm486 13q111-20 169-10 71-26 113-28v38z"/>
</svg>"""
static var baked: Texture2D

static func texture() -> Texture2D:
	if baked != null: return baked
	var image := Image.new()
	if image.load_svg_from_string(RAIL_PRINT) != OK:
		image = Image.create(3,1,false,Image.FORMAT_RGB8)
		image.fill(Color("#789797"))
	image.generate_mipmaps()
	baked = ImageTexture.create_from_image(image)
	return baked
