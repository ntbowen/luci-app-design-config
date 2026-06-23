local nxfs = require 'nixio.fs'
local nutil = require 'nixio.util'
local name = 'design'
local uci = require 'luci.model.uci'.cursor()

local mode, navbar, navbar_proxy, accent_color, bg_color, wallpaper_url
if nxfs.access('/etc/config/design') then
    mode         = uci:get_first('design', 'global', 'mode')
    navbar       = uci:get_first('design', 'global', 'navbar')
    navbar_proxy = uci:get_first('design', 'global', 'navbar_proxy')
    accent_color = uci:get_first('design', 'global', 'accent_color') or ''
    bg_color     = uci:get_first('design', 'global', 'bg_color')     or ''
    wallpaper_url = uci:get_first('design', 'global', 'wallpaper_url') or ''
end

-- [[ 设置 ]]--
br = SimpleForm('config', translate('Design Config'), translate('Here you can set the mode of the theme and change the proxy tool icon in the navigation bar. [Recommend Chrome]'))
br.reset = false
br.submit = false
s = br:section(SimpleSection) 

o = s:option(ListValue, 'mode', translate('Theme mode'))
o:value('normal', translate('Follow System'))
o:value('light', translate('Force Light'))
o:value('dark', translate('Force Dark'))
o.default = mode
o.rmempty = false
o.description = translate('You can choose Theme color mode here')

o = s:option(ListValue, 'navbar', translate('Navigation bar setting'))
o:value('display', translate('Display navigation bar'))
o:value('close', translate('Close navigation bar'))
o.default = navbar
o.rmempty = false
o.description = translate('The navigation bar is display by default')

o = s:option(ListValue, 'navbar_proxy', translate('Navigation bar proxy'))
o:value('openclash', 'openclash')
o:value('shadowsocksr', 'shadowsocksr')
o:value('vssr', 'vssr')
o:value('passwall', 'passwall')
o:value('passwall2', 'passwall2')
o.default = navbar_proxy
o.rmempty = false
o.description = translate('OpenClash by default')

o = s:option(Value, 'accent_color', translate('Accent color'))
o.default = accent_color
o.rmempty = true
o.placeholder = '#5ea69b'
o.description = translate('Custom accent color (hex, e.g. #5ea69b). Leave empty to use default.')

o = s:option(Value, 'bg_color', translate('Background color'))
o.default = bg_color
o.rmempty = true
o.placeholder = '#f1f4f5'
o.description = translate('Custom background color (hex). Leave empty to use default.')

o = s:option(Value, 'wallpaper_url', translate('Wallpaper URL'))
o.default = wallpaper_url
o.rmempty = true
o.placeholder = 'https://example.com/wallpaper.jpg'
o.description = translate('Wallpaper image URL (http/https or absolute path). Leave empty to disable.')

o = s:option(Button, 'save', translate('Save Changes'))
o.inputstyle = 'reload'

local function write_config_json()
    local json_fields = { 'mode', 'navbar', 'navbar_proxy', 'accent_color', 'bg_color', 'wallpaper_url' }
    local parts = {}
    for _, key in ipairs(json_fields) do
        local val = uci:get_first('design', 'global', key) or ''
        val = val:gsub('\\', '\\\\'):gsub('"', '\\"')
        parts[#parts + 1] = ('"%s":"%s"'):format(key, val)
    end
    nxfs.writefile('/www/luci-static/design/config.json', '{' .. table.concat(parts, ',') .. '}')
end

function br.handle(self, state, data)
    if state == FORM_VALID then
        local fields = { 'mode', 'navbar', 'navbar_proxy', 'accent_color', 'bg_color', 'wallpaper_url' }
        for _, key in ipairs(fields) do
            local val = data[key]
            if val ~= nil then
                if val == '' then
                    uci:delete('design', '@global[0]', key)
                else
                    uci:set('design', '@global[0]', key, val)
                end
            end
        end
        uci:commit('design')
        write_config_json()
    end
    return true
end

return br
