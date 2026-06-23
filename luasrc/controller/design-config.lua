module("luci.controller.design-config", package.seeall)

function index()
	if not nixio.fs.access('/www/luci-static/design/css/style.css') then
		return
	end

	local page = entry({"admin", "system", "design-config"}, call("action_main"), _("Design Config"), 90)
	page.acl_depends = { "luci-app-design-config" }

	entry({"admin", "system", "design-config", "save"},          call("action_save"),          nil).leaf = true
	entry({"admin", "system", "design-config", "upload"},        call("action_upload"),        nil).leaf = true
	entry({"admin", "system", "design-config", "list_uploads"},  call("action_list_uploads"),  nil).leaf = true
	entry({"admin", "system", "design-config", "delete_upload"}, call("action_delete_upload"), nil).leaf = true
	entry({"admin", "system", "design-config", "bing"},          call("action_bing_proxy"),    nil).leaf = true
end

function write_config_json(uci)
	local fields = { 'mode', 'navbar', 'navbar_proxy', 'accent_color', 'bg_color',
	                 'header_color', 'sidebar_color', 'card_color',
	                 'wallpaper_url', 'wallpaper_mode', 'wallpaper_interval' }
	local parts = {}
	for _, key in ipairs(fields) do
		local val = uci:get_first('design', 'global', key) or ''
		val = val:gsub('\\', '\\\\'):gsub('"', '\\"')
		parts[#parts + 1] = ('"%s":"%s"'):format(key, val)
	end
	require('nixio.fs').writefile('/www/luci-static/design/config.json',
		'{' .. table.concat(parts, ',') .. '}')
end

function action_main()
	local uci  = require('luci.model.uci').cursor()
	local tmpl = require('luci.template')

	local cfg = {}
	local fields = { 'mode', 'navbar', 'navbar_proxy', 'accent_color', 'bg_color',
	                 'header_color', 'sidebar_color', 'card_color',
	                 'wallpaper_url', 'wallpaper_mode', 'wallpaper_interval' }
	for _, k in ipairs(fields) do
		cfg[k] = uci:get_first('design', 'global', k) or ''
	end

	tmpl.render('design-config/index', { cfg = cfg })
end

function action_save()
	local uci  = require('luci.model.uci').cursor()
	local http = require('luci.http')

	http.prepare_content('application/json')

	local fields = { 'mode', 'navbar', 'navbar_proxy', 'accent_color', 'bg_color',
	                 'header_color', 'sidebar_color', 'card_color',
	                 'wallpaper_url', 'wallpaper_mode', 'wallpaper_interval' }
	local safe_color = function(s) return s and s:match('^#[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]') end
	local safe_url   = function(s)
		return s and #s > 0 and not s:match('[<>"\']') and
		       (s:match('^https?://') or s:match('^/'))
	end

	for _, key in ipairs(fields) do
		local val = http.formvalue(key)
		if val ~= nil then
			if (key == 'accent_color' or key == 'bg_color' or key == 'header_color' or key == 'sidebar_color' or key == 'card_color') and val ~= '' and not safe_color(val) then
				http.write('{"ok":false,"err":"invalid color"}')
				return
			end
			if key == 'wallpaper_url' and val ~= '' and not safe_url(val) then
				http.write('{"ok":false,"err":"invalid url"}')
				return
			end
			if val == '' then
				uci:delete('design', '@global[0]', key)
			else
				uci:set('design', '@global[0]', key, val)
			end
		end
	end

	uci:commit('design')
	write_config_json(uci)
	http.write('{"ok":true}')
end

function action_upload()
	local http  = require('luci.http')
	local nxfs  = require('nixio.fs')

	http.prepare_content('application/json')

	local upload_dir = '/www/luci-static/design/wallpaper/'
	nxfs.mkdirr(upload_dir)

	local saved_path = nil
	local saved_name = nil
	local fh         = nil
	local err        = nil
	local size        = 0
	local max_size    = 40 * 1024 * 1024

	http.setfilehandler(function(meta, chunk, eof)
		if err then return end
		if meta and not fh then
			local orig = (meta.file or 'wallpaper.jpg'):match('[^/\\]+$') or 'wallpaper.jpg'
			local safe = orig:match('[%w%.%-_]+') or 'wallpaper.jpg'
			if not (safe:match('%.[jJ][pP][eE]?[gG]$') or
			        safe:match('%.[pP][nN][gG]$') or
			        safe:match('%.[wW][eE][bB][pP]$')) then
				err = 'unsupported format'
				return
			end
			local ts   = tostring(os.time())
			local ext  = safe:match('%.[^%.]+$') or '.jpg'
			local base = safe:match('^(.+)%.[^%.]+$') or safe
			saved_name = base .. '_' .. ts .. ext
			saved_path = upload_dir .. saved_name
			fh = io.open(saved_path, 'wb')
			if not fh then err = 'cannot write file' return end
		end
		if chunk and fh then
			size = size + #chunk
			if size > max_size then
				fh:close(); fh = nil
				nxfs.unlink(saved_path)
				err = 'file too large (max 10MB)'
				return
			end
			fh:write(chunk)
		end
		if eof and fh then
			fh:close(); fh = nil
		end
	end)

	-- trigger form parsing
	http.formvalue('__trigger__')

	if err then
		http.write('{"ok":false,"err":"' .. err .. '"}')
	elseif saved_name then
		local url = '/luci-static/design/wallpaper/' .. saved_name
		http.write('{"ok":true,"url":"' .. url .. '"}')
	else
		http.write('{"ok":false,"err":"no file received"}')
	end
end

function action_list_uploads()
	local http = require('luci.http')
	local nxfs = require('nixio.fs')
	http.prepare_content('application/json')
	local dir   = '/www/luci-static/design/wallpaper/'
	local items = {}
	local iter  = nxfs.dir(dir)
	if iter then
		for name in iter do
			if name:match('%.[jJ][pP][eE]?[gG]$') or
			   name:match('%.[pP][nN][gG]$') or
			   name:match('%.[wW][eE][bB][pP]$') then
				local st = nxfs.stat(dir .. name)
				local sz = st and st.size or 0
				items[#items+1] = '{"name":"' .. name .. '",' ..
					'"url":"/luci-static/design/wallpaper/' .. name .. '",' ..
					'"size":' .. tostring(sz) .. '}'
			end
		end
	end
	http.write('[' .. table.concat(items, ',') .. ']')
end

function action_delete_upload()
	local http = require('luci.http')
	local nxfs = require('nixio.fs')
	http.prepare_content('application/json')
	local name = (http.formvalue('name') or ''):match('[%w%.%-_]+')
	if not name then
		http.write('{"ok":false,"err":"invalid name"}')
		return
	end
	if not (name:match('%.[jJ][pP][eE]?[gG]$') or
	        name:match('%.[pP][nN][gG]$') or
	        name:match('%.[wW][eE][bB][pP]$')) then
		http.write('{"ok":false,"err":"invalid type"}')
		return
	end
	local path = '/www/luci-static/design/wallpaper/' .. name
	if nxfs.stat(path) then
		nxfs.unlink(path)
		http.write('{"ok":true}')
	else
		http.write('{"ok":false,"err":"not found"}')
	end
end

function action_bing_proxy()
	local http  = require('luci.http')
	local nxfs  = require('nixio.fs')

	http.prepare_content('application/json')

	local cache_file = '/tmp/bing_wallpapers.json'
	local cache_ttl  = 3600
	local nocache    = http.formvalue('nocache')

	if not nocache then
		local stat = nxfs.stat(cache_file)
		if stat and (os.time() - stat.mtime) < cache_ttl then
			local data = nxfs.readfile(cache_file)
			if data then http.write(data) return end
		end
	end

	-- fetch 4 batches: idx=0,8,16,24 (each returns max 8 images = 32 total)
	local all_images = {}
	local fetch_ok = false
	for _, idx in ipairs({0, 8, 16, 24}) do
		local batch = nil
		pcall(function()
			local url = 'https://bing.com/HPImageArchive.aspx?format=js&idx=' ..
				tostring(idx) .. '&n=8&mkt=zh-CN'
			local f = io.popen("curl -s --max-time 10 -A 'Mozilla/5.0' '" .. url .. "'")
			if f then
				batch = f:read('*a')
				f:close()
			end
		end)
		if batch and batch:match('^{') then
			fetch_ok = true
			-- find start of images array using bracket-depth matching
			local p = batch:find('"images"')
			local s = p and batch:find('%[', p)
			if s then
				local depth = 0
				local e = s
				repeat
					local c = batch:sub(e, e)
					if c == '[' or c == '{' then depth = depth + 1
					elseif c == ']' or c == '}' then depth = depth - 1 end
					e = e + 1
				until depth == 0 or e > #batch
				-- inner content without outer brackets
				local inner = batch:sub(s + 1, e - 2)
				if inner and #inner > 2 then
					all_images[#all_images + 1] = inner
				end
			end
		end
	end

	if fetch_ok and #all_images > 0 then
		local result = '{"images":[' .. table.concat(all_images, ',') .. ']}'
		nxfs.writefile(cache_file, result)
		http.write(result)
	else
		local cached = nxfs.readfile(cache_file)
		if cached then
			http.write(cached)
		else
			http.write('{"images":[],"error":"fetch failed"}')
		end
	end
end
