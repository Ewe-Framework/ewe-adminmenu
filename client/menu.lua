local t,send=Admin.Locale,Admin.Request
local icons={TOOLS=57698,PLAYERS=57764,VEHICLES=57813,TELEPORT=57617,NOCLIP=57635,WAYPOINT=57635,
    RETURN=57672,COORDS=57516,VEHICLE=57813,REPAIR=57777,PLATE=57727,CHANGE_PLATE=57727,DELETE_VEHICLE=57741,REFRESH=57669,ACCESS=57688,FREEZE=57701,
    GOTO=57635,BRING=57617,UNFREEZE=57721,PLAYER=57759,SEARCH=57681,CLEAR_SEARCH=57778,
    SERVER=57683,DATE_TIME=58116,WEATHER=57878,HEAL_SELF=58222,HEAL_PLAYER=58222,GODMODE=57855,DISPLAY_COORDS=57516,
    COPY=57502,ANNOUNCEMENTS=57909,CHANGE_TIME=57479,FREEZE_TIME=57824,FREEZE_WEATHER=57701,
    CHANGE_DATE=57443,FREEZE_DATE=58116,CHANGE_WEATHER=57878,BANS=57425,BAN_PLAYER=57425,KILL_PLAYER=57889,KICK_PLAYER=57763,
    SPECTATE_PLAYER=57530,WARN_PLAYER=57747,WARNINGS=57845,MODIFY_VEHICLE=57777,PERFORMANCE=57791,
    MAX_PERF=57780,WHEELS=57519,LIGHTS=57794,
    BODYWORK=57813,PAINT=57821,STOCK=57672,PREVIOUS=57416,NEXT=57417,
    REFRESH_RECORDS=57669,KICKS=57845,BAN_HISTORY=57845,IDENTIFIERS=57759}

local state,stack
local function push(key,params)
    stack[#stack+1]={key=key,params=params}
    Admin.Render()
end

local function back()
    if #stack<=1 then return end
    if table.remove(stack).key=='MODIFY_VEHICLE' then
        Admin.EndModifications()
        state.mods=nil
    end
    Admin.Render()
end

local function input(key,fields,confirm,message)
    return Admin.Dialog({title=t[key],fields=fields,confirm=t[confirm or 'CONFIRM'],cancel=t.CANCEL,message=message})
end

local function number(label,min,max,value)
    return {label=label,type='number',min=min,max=max,value=value,required=true,step=1}
end

local function server(key,p,w,add,menu,toggle)
    if key=='SERVER' then
        if p.Announcements then
            add('ANNOUNCEMENTS',function()
                local draft=Admin.Dialog({composer=true,locale=t,announcementIcons=Config.AnnouncementIcons,
                    announcementDuration=Config.AnnouncementDuration,maxAnnouncementDuration=Config.MaxAnnouncementDuration})
                if draft then send('announce',draft) end
            end,true)
        end
        if p.ChangeTime or p.ChangeDate then menu('DATE_TIME') end
        if p.ChangeWeather then menu('WEATHER') end
        if p.BanPlayer then add('BANS',function() send('bans') end,true) end
    elseif key=='DATE_TIME' then
        if p.ChangeTime then
            add('CHANGE_TIME',function()
                local v=input('CHANGE_TIME',{number(t.HOUR,0,23,w.hour),number(t.MINUTE,0,59,w.minute)})
                if v then send('time',{hour=v[1],minute=v[2]}) end
            end,false,('%02d:%02d'):format(w.hour,w.minute))
            toggle('FREEZE_TIME','freezeTime',w.timeFrozen)
        end
        if p.ChangeDate then
            add('CHANGE_DATE',function()
                local v=input('CHANGE_DATE',{{label=t.DATE,type='date',required=true,min='1898-01-01',max='2499-12-31',
                    value=('%04d-%02d-%02d'):format(w.year,w.month,w.day)}})
                if v then
                    local y,m,d=v[1]:match('^(%d+)-(%d+)-(%d+)$')
                    send('date',{year=tonumber(y),month=tonumber(m),day=tonumber(d)})
                end
            end,false,('%02d/%02d/%04d'):format(w.day,w.month,w.year))
            toggle('FREEZE_DATE','freezeDate',w.dateFrozen)
        end
    elseif p.ChangeWeather then
        add('CHANGE_WEATHER',function()
            local fields={{label=t.WEATHER,options=state.types,value=w.weather,required=true,searchable=true,placeholder=t.SEARCH_WEATHER}}
            if not w.weatherFrozen then fields[2]=number(t.TRANSITION,0,300,w.transition) end
            local v=input('CHANGE_WEATHER',fields)
            if v then send('weather',{weather=v[1],seconds=v[2]}) end
        end,false,w.weather)
        toggle('FREEZE_WEATHER','freezeWeather',w.weatherFrozen)
    end
end

function Admin.Render()
    if not state or not Admin.browsing then return end
    local frame=stack[#stack]
    local key,p=frame.key,state.permissions
    local page={title=t[key],subtitle=#stack>1 and t[stack[#stack-1].key] or state.title or t[state.role:upper()] or state.role,
        icon=57855,items={},depth=#stack,accent=Config.PrimaryColour,onBack=#stack>1 and back or nil,
        rotate=Admin.flying and Admin.RotateFlight or nil,
        labels={increase=t.INCREASE,decrease=t.DECREASE,back=t.BACK,close=t.CLOSE,look=t.LOOK_AROUND,enabled=t.ON,disabled=t.OFF}}
    page.onClose=function(escape)
        if escape then
            Admin.closing=true
            SetTimeout(250,function() Admin.closing=false end)
        end
        Admin.Close()
    end
    local function add(id,run,arrow,value,label)
        local item={label=label or t[id],icon=icons[id] or icons.TOOLS,arrow=arrow,value=value,onSelect=run,closeOnSelect=false}
        page.items[#page.items+1]=item
        return item
    end
    local function menu(id) add(id,function() push(id) end,true) end
    local function toggle(id,action,value)
        add(id,function() send(action,{enabled=not value}) end,false,value and t.ON or t.OFF)
    end
    if key=='TITLE' then
        if p.NoClip or p.Teleport or p.Godmode or p.DisplayCoords or p.HealPlayer then menu('TOOLS') end
        if state.canList then add('PLAYERS',function()
            state.roster,state.query=nil,''
            push('PLAYERS')
            send('players')
        end,true) end
        if p.SpawnVehicle or p.RepairVehicle or p.DeleteVehicle or p.ModifyVehicle then menu('VEHICLES') end
        if p.Announcements or p.ChangeTime or p.ChangeDate or p.ChangeWeather or p.BanPlayer then menu('SERVER') end
    elseif key=='TOOLS' then
        if p.NoClip then toggle('NOCLIP','noclip',state.flying) end
        if p.Teleport then menu('TELEPORT') end
        if p.HealPlayer then add('HEAL_SELF',function() send('healSelf') end) end
        if p.Godmode then toggle('GODMODE','god',state.god) end
        if p.DisplayCoords then
            toggle('DISPLAY_COORDS','coords',state.coords)
            add('COPY',function() send('copy') end)
        end
    elseif key=='TELEPORT' then
        add('WAYPOINT',function() send('teleport',{mode='waypoint'}) end)
        add('COORDS',function()
            local fields={number('X',-10000,10000),number('Y',-10000,10000),number('Z',-200,2000)}
            for _,f in ipairs(fields) do f.row,f.step='xyz','any' end
            local v=input('COORDS',fields,'GO')
            if v then send('teleport',{mode='coords',x=v[1],y=v[2],z=v[3]}) end
        end)
        add('RETURN',function() send('teleport',{mode='return'}) end).disabled=not state.previous
    elseif key=='SERVER' or key=='DATE_TIME' or key=='WEATHER' then
        server(key,p,state.world,add,menu,toggle)
    elseif key=='VEHICLES' or state.mods then
        Admin.VehicleMenu(state,frame,page,add,menu,push,input)
    else
        Admin.PlayerMenu(state,frame,page,add,push,input)
    end
    if not exports['ewe-ui']:ShowContextPage(page) then Admin.Close() end
end

function Admin.ClearMenu()
    state,stack=nil,nil
end

RegisterNetEvent('ewe:admin:rosterChanged',function(target)
    if source ~= 65535 or not stack or not stack[2] or stack[2].key ~= 'PLAYERS' then return end
    if #stack > 2 and state.target and state.target.id == target and not Admin.browsing then
        return Admin.Close()
    end
    send('players')
end)

function Admin.Update(kind,data)
    if kind=='open' then
        state,stack=data,{}
        return push('TITLE')
    end
    if not state then return end
    local key=stack[#stack].key
    if kind=='world' or kind=='clock' then
        state.world=data
        if key~='DATE_TIME' and (key~='WEATHER' or kind=='clock') then return end
    elseif kind=='coords' then state.coords=data.enabled
    elseif kind=='mods' and key=='VEHICLES' then
        state.mods=data
        return push('MODIFY_VEHICLE')
    elseif kind=='modify' and state.mods and state.mods.net==data.net then
        state.mods=data
    elseif kind=='done' then
        state.god,state.world=data.god,data.world
        if (data.action=='kick' or data.action=='ban') and stack[2] and stack[2].key=='PLAYERS' then
            while #stack>2 do table.remove(stack) end
            state.roster=nil
            send('players')
        elseif data.action=='unban' and key=='BANS' then send('bans') end
    elseif (kind=='players' or kind=='saved') and stack[2] and stack[2].key=='PLAYERS' then
        state.roster=data
        if #stack>2 then
            local target=state.target
            state.target=nil
            for _,player in ipairs(data.players) do
                if not player.joining and player.id==target.id and player.account==target.account then state.target=player break end
            end
            while #stack>(state.target and 3 or 2) do table.remove(stack) end
        end
    elseif kind=='records' then
        local view=data.view:upper()
        if view=='BANS' then
            if key~='SERVER' and key~=view then return end
        elseif (key~='PLAYER' and key~=view) or not state.target
            or state.target.id~=data.id or state.target.account~=data.account then return end
        if key~=view then return push(view,data) end
        stack[#stack].params=data
    else return end
    Admin.Render()
end
