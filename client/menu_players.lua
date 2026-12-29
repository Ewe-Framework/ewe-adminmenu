local t,send=Admin.Locale,Admin.Request
local function reason()
    return {label=t.REASON,required=true,pattern='.*\\S.*',maxLength=255}
end
local function sortedKeys(map)
    local keys={}
    for key in pairs(map) do keys[#keys+1]=key end
    table.sort(keys)
    return keys
end
local function roleTitle(roster,role)
    return roster.roles and roster.roles[role] and roster.roles[role].title or t[role:upper()] or role
end
local function access(state,input)
    local player,roster=state.target,state.roster
    local roles=sortedKeys(roster.roles)
    local options={}
    for i,role in ipairs(roles) do options[i]={value=role,label=roleTitle(roster,role)} end
    local fields={{label=t.ROLE,value=player.role,options=options}}
    local keys=roster.managePermissions and sortedKeys(state.registry) or {}
    for _,key in ipairs(keys) do
        local choices={}
        for _,role in ipairs(roles) do
            local default=roster.roles[role].defaults[key] and t.ALLOW or t.DENY
            choices[role]={{value='inherit',label=t.INHERIT..' ('..default..')'},
                {value='true',label=t.ALLOW},{value='false',label=t.DENY}}
        end
        local value=player.overrides[key]
        fields[#fields+1]={label=t[state.registry[key]],value=value==nil and 'inherit' or tostring(value),
            options=choices[player.role],optionsByValue=choices,dependsOn=1}
    end
    local v=input('ACCESS',fields,'SAVE',player.name)
    if not v or state.target~=player then return end
    local overrides={}
    for i,key in ipairs(keys) do
        if v[i+1]~='inherit' then overrides[key]=v[i+1]=='true' end
    end
    send('save',{id=player.id,account=player.account,role=v[1],overrides=overrides})
end

local function list(state,add,push,input,note)
    local roster=state.roster
    add('SEARCH',function()
        local v=input('PLAYERS',{{label=t.SEARCH,value=state.query,maxLength=64}})
        if v then
            state.query=v[1]:match('^%s*(.-)%s*$')
            Admin.Render()
        end
    end,false,state.query)
    if state.query~='' then add('CLEAR_SEARCH',function() state.query='' Admin.Render() end) end
    add('REFRESH',function() send('players') end)
    if not roster then return note(t.LOADING) end
    local found=false
    for _,player in ipairs(roster.players) do
        local label='#'..player.id..'  '..player.name
        if (label..' #'..(player.account or '')):lower():find(state.query:lower(),1,true) then
            found=true
            local info=player.self and t.YOU or player.joining and t.JOINING or player.frozen and t.FREEZE..' / '..t.ON
                or player.role and roleTitle(roster,player.role) or ''
            local allowed=player.canAct or player.canBan or player.canTeleport or player.canFreeze or player.editable
                or (state.permissions.ManageInventory and player.canManageInventory and GetResourceState('ewe-inventory')=='started')
            add('PLAYER',function() state.target=player push('PLAYER') end,not not allowed,info,label).disabled=not allowed
        end
    end
    if not found then note(state.query~='' and t.EMPTY or t.NO_PLAYERS) end
end

local function records(state,bans,add,input,note,request)
    local rows,n=state.records.rows,state.records.page
    local function load(index)
        if bans then send('bans',{page=index}) else request('warnings',{page=index}) end
    end
    if n>0 then add('PREVIOUS',function() load(n-1) end) end
    if #rows==0 then note(t.NO_RECORDS) end
    for _,row in ipairs(rows) do
        local title=t.ACCOUNT:gsub('{id}',tostring(row.account_id))..'  /  #'..row.id
        local detail=title..'\n'..row.issued..' UTC  /  '..t.STAFF..' #'..row.issued_by..'\n'
        if bans then
            detail=detail..t.EXPIRY..' '..(row.expiry or t.PERMANENT)..'\n'..row.reason
            add('BAN_PLAYER',function()
                local v=input('UNBAN',{reason()},'UNBAN',detail)
                if v then send('unban',{banId=row.id,reason=v[1]}) end
            end,true,nil,title..' / '..row.reason)
        else note(detail..row.reason) end
    end
    if #rows==25 then add('NEXT',function() load(n+1) end) end
    add('REFRESH_RECORDS',function() load(n) end)
end

function Admin.PlayerMenu(state,frame,page,add,push,input)
    local key,p,player=frame.key,state.permissions,state.target
    local function note(label) page.items[#page.items+1]={type='text',label=label} end
    local function request(action,data)
        if player~=state.target then return end
        data=data or {}
        data.id,data.account=player.id,player.account
        send(action,data)
    end
    if key=='PLAYERS' then return list(state,add,push,input,note) end
    if key=='BANS' or key=='WARNINGS' then return records(state,key=='BANS',add,input,note,request) end
    if key=='BAN_PLAYER' then
        local draft=frame.params
        note(player.name..' / '..draft.reason)
        local minutes=add('BAN_PLAYER',nil,false,draft.minutes,t.MINUTES)
        minutes.min,minutes.max,minutes.keepInvalid=1,state.maxMinutes,true
        minutes.onChange=function(n) draft.minutes=n end
        add('BAN_PLAYER',function() request('ban',{minutes=draft.minutes,reason=draft.reason}) end).requiresValid=true
        return
    end
    page.title=player.name
    page.subtitle=t.ACCOUNT:gsub('{id}',tostring(player.account))
    if p.ManageInventory and player.canManageInventory and GetResourceState('ewe-inventory')=='started' then
        add('MANAGE_INVENTORY',function()
            Admin.Close()
            TriggerServerEvent('ewe-inventory:admin',player.id,player.account)
        end)
    end
    if player.canTeleport then
        add('GOTO',function() request('teleportPlayer',{mode='go'}) end)
        add('BRING',function() request('teleportPlayer',{mode='bring'}) end)
    end
    if player.canFreeze then
        add(player.frozen and 'UNFREEZE' or 'FREEZE',function() request('freeze',{enabled=not player.frozen}) end)
    end
    if player.canAct then
        if p.HealPlayer then add('HEAL_PLAYER',function() request('heal') end) end
        if p.SpectatePlayer then add('SPECTATE_PLAYER',function() request('spectate') end) end
        if p.KillPlayer then add('KILL_PLAYER',function()
            if input('KILL_PLAYER',{{source='confirm'}},nil,player.name..'?') then request('kill') end
        end) end
        local function moderate(id,action)
            add(id,function()
                local v=input(id,{reason()},nil,player.name)
                if v then request(action,{reason=v[1]}) end
            end)
        end
        if p.WarnPlayer then moderate('WARN_PLAYER','warn') end
        if p.KickPlayer then moderate('KICK_PLAYER','kick') end
        if p.WarnPlayer then add('WARNINGS',function() request('warnings') end,true) end
    end
    if player.canBan then add('BAN_PLAYER',function()
        local options={}
        for _,n in ipairs(state.durations) do
            local label=n==0 and t.PERMANENT or n%1440==0 and (n//1440)..' '..t.DAYS
                or n%60==0 and (n//60)..' '..t.HOURS or n..' '..t.MINUTES
            options[#options+1]={value=tostring(n),label=label}
        end
        options[#options+1]={value='custom',label=t.CUSTOM}
        local v=input('BAN_PLAYER',{reason(),{label=t.DURATION,options=options}},'BAN_PLAYER',player.name)
        if not v or state.target~=player then return end
        if v[2]=='custom' then push('BAN_PLAYER',{reason=v[1],minutes=math.min(60,state.maxMinutes)})
        else request('ban',{reason=v[1],minutes=tonumber(v[2])}) end
    end) end
    if player.editable then add('ACCESS',function() access(state,input) end) end
    if #page.items==0 then note(t.NO_ACTIONS) end
end
