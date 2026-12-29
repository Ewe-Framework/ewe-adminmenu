local t,send=Admin.Locale,Admin.Request
-- Approximate screen colours in vehicle paint index order.
local paint={}
for hex in ([[
0d1116 1c1d21 32383d 454b4f 999da0 c2c4c6 979a97 637380 63625c 3c3f47
444e54 1d2129 13181f 26282a 515554 151921 1e2429 333a3c 8c9095 39434d
506272 1e232f 363a3f a0a199 d3d3d3 b7bfca 778794 c00e1a da1918 b6111b
a51e23 7b1a22 8e1b1f 6f1818 49111d b60f25 d44a17 c2944f f78616 cf1f21
732021 f27d20 ffc91f 9c1016 de0f18 8f1e17 a94744 b16c51 371c25 132428
122e2b 12383c 31423f 155c2d 1b6770 66b81f 22383e 1d5a3f 2d423f 45594b
65867f 222e46 233155 304c7e 47578f 637ba7 394762 d6e7f1 76afbe 345e72
0b9cf1 2f2d52 282c4d 2354a1 6ea3c6 112552 1b203e 275190 608592 2446a8
4271e1 3b39e0 1f2852 253aa7 1c3551 4c5f81 58688e 74b5d8 ffcf20 fbe212
916532 e0e13d 98d223 9b8c78 503218 473f2b 221b19 653f23 775c3e ac9975
6c6b4b 402e2b a4965f 46231a 752b19 bfae7b dfcda7 f7edd5 3a2a1b 785f33
b5a079 fffff6 eaeaea b0ab94 453831 2a282b 726c57 6a747c 354158 9ba0a8
5870a1 eae6de dfddd0 f2ad2e f9a458 83c566 f1cc40 4cc3da 4e6443 bcac8f
f8a359 ffffef ffffff f21f99 fdd6cd df5891 f6ae20 83f23a 10c6f3 3c4f76
1d2243 0e0d14 9f9e8a 621276 0b1421 211422 16191d 621010 6f1e58 999590
1e2022 151c24 223325 6f6f5c 7a7566 b3a079 c4c4c4 1a2b38 d7b25b bba32e
6a3c46]]):gmatch('%x+') do paint[#paint+1]='#'..hex end
local xenon={'#ffffff','#315aff','#18cfff','#54ffbd','#a4ff32','#ffef30','#ffc042',
    '#ff801b','#ff3030','#ffa0cf','#ff329e','#a449ff','#5728bb'}
local palettes={primary=true,secondary=true,pearl=true,rim=true}
local wheelOrder={'wheelType','mod23','rim','custom23','tyreSmoke','tyreSmokeRGB','mod24','custom24'}

local function option(key,id)
    if palettes[key] then return {value=id,colour=paint[id+1]} end
    if key=='plateStyle' then return {value=id,label=t.PLATE_STYLES[id+1] or '#'..id} end
    return {value=id,label=t.XENON_NAMES[id+1] or t.DEFAULT,colour=xenon[id+1] or false}
end

function Admin.VehicleMenu(state,frame,page,add,menu,push,input)
    local p,mods,group=state.permissions,state.mods,frame.key
    if group=='VEHICLES' then
        if p.SpawnVehicle then add('VEHICLE',function()
            local fields={{label=t.MODEL,source='vehicles',searchable=true,required=true,minSearch=1,showValueOnly=true,
                placeholder=t.SEARCH_MODEL,empty=t.NO_MODELS,invalid=t.SELECT_MODEL},
                {label=t.ENTER,type='checkbox',checked=Config.EnterVehicle}}
            if p.DeleteVehicle then fields[3]={label=t.REPLACE,type='checkbox',checked=false} end
            input('VEHICLE',fields,'VEHICLE')
        end) end
        if p.RepairVehicle then add('REPAIR',function() send('repair') end) end
        if p.ModifyVehicle then add('MODIFY_VEHICLE',function() send('mods') end,true) end
        if p.DeleteVehicle then add('DELETE_VEHICLE',function() input('DELETE_VEHICLE',{{source='deleteVehicle'}},'DELETE') end) end
        return
    end
    local function modify(key,value) send('modify',{net=mods.net,key=key,value=value}) end
    local byKey,groups,rows={},{},{}
    for _,o in ipairs(mods.options) do
        byKey[o.key]=o
        if group=='MODIFY_VEHICLE' and not groups[o.group] then
            groups[o.group]=true
            menu(o.group)
        end
        if group==o.group then rows[#rows+1]=o end
    end
    if group=='MODIFY_VEHICLE' then
        if not groups.PLATE then menu('PLATE') end
        add('MAX_PERF',function() modify('max',true) end)
        add('STOCK',function() modify('stock',true) end)
        return
    end
    if group=='PLATE' then
        add('CHANGE_PLATE',function()
            input('CHANGE_PLATE',{{source='changePlate',label=t.PLATE_TEXT,type='text',required=true,maxLength=8,
                pattern='[a-zA-Z0-9 ]*[a-zA-Z0-9][a-zA-Z0-9 ]*'}},'SAVE',t.PLATE_HINT)
        end,true,mods.plate)
    elseif group=='WHEELS' then
        rows={}
        for _,key in ipairs(wheelOrder) do rows[#rows+1]=byKey[key] end
    elseif group=='CHOICES' then
        local key=frame.params
        local o=byKey[key]
        if not o then return page.onBack() end
        local custom=byKey[key..'RGB']
        page.title=t[key]
        page.type=palettes[key] and 'palette' or 'grid'
        page.caption=palettes[key] and t.PALETTE or nil
        page.display=custom and custom.value or nil
        if not page.display then page.value=o.value end
        page.options={}
        for i=o.min,o.max do page.options[#page.options+1]=option(key,i) end
        page.onChange=function(value) modify(key,value) end
        return
    end
    for _,o in ipairs(rows) do
        local key,value=o.key,o.value
        local name=t[key] or o.label or (key:match('^extra') and t.EXTRA or t.MOD)..' '..(key:match('%d+$') or '')
        if key=='mod48' and byKey.livery then name=t.MOD_LIVERY end
        if palettes[key] or key=='xenonColour' or key=='plateStyle' then
            local custom=byKey[key..'RGB'] and byKey[key..'RGB'].value
            local choice=option(key,value)
            local item=add(group,function() push('CHOICES',key) end,true,custom or choice.label or '#'..value,name)
            item.colour=custom or choice.colour
        elseif key:match('RGB$') then
            local item=add(group,function()
                local result=input(key,{{label=name,type='color',value=value or '#ffffff'}})
                if result then modify(key,result[1]) end
            end,true,value or t.DEFAULT,name)
            item.colour=value or false
        elseif o.min~=nil then
            local item=add(group,nil,false,math.max(o.min,math.min(o.max,value)),name)
            item.min,item.max=o.min,o.max
            item.onChange=function(n) modify(key,n) end
        else
            local enabled=value==true or value==1
            add(group,function() modify(key,not enabled) end,false,enabled,name)
        end
    end
end
