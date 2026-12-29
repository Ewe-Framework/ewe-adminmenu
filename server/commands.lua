local core=exports['ewe-core']
local request=AdminActions.request
local t=setmetatable({}, {__index=function(_,key)
    return (Locales[Config.Language] or {})[key] or Locales['en-NZ'][key]
end})

local function command(name,permission,help,params,run)
    local ok=core:RegisterCommand(name,{permission=permission,help=help,params=params},function(src,args)
        if run(src,args)==false then
            local usage='/'..name
            for _,param in ipairs(params or {}) do usage=usage..' '..param.name end
            TriggerClientEvent('chat:addMessage',src,{args={t.TITLE,t.CMD_USAGE:format(usage)}})
        end
    end)
    if not ok then print(('EWE admin command /%s already registered'):format(name)) end
end

command('tp','Teleport',t.CMD_TP,{{name='x'},{name='y'},{name='z'}},function(src,args)
    if #args~=3 then return false end
    request(src,'teleport',{mode='coords',x=tonumber(args[1]),y=tonumber(args[2]),z=tonumber(args[3])})
end)

command('tpm','Teleport',t.WAYPOINT,nil,function(src,args)
    if #args~=0 then return false end
    request(src,'teleport',{mode='waypoint'})
end)

command('car','SpawnVehicle',t.CMD_CAR,{{name='model',help=t.CMD_MODEL}},function(src,args)
    if #args~=1 or #args[1]>64 or not args[1]:match('^[%w_%-]+$') then return false end
    -- Model natives are client-side. The vehicle request rechecks access and cooldown.
    TriggerClientEvent('ewe:admin:reply',src,'resolveVehicle',{model=args[1]:lower()})
end)

command('fix','RepairVehicle',t.REPAIR,nil,function(src,args)
    if #args~=0 then return false end
    request(src,'repair',{})
end)

command('revive','HealPlayer',t.CMD_REVIVE,{{name='[id]',help=t.CMD_TARGET}},function(src,args)
    if #args==0 then return request(src,'healSelf',{}) end
    if #args~=1 or not args[1]:match('^%d+$') then return false end
    local id=math.tointeger(tonumber(args[1]))
    if not id or id<1 then return false end
    request(src,'heal',{id=id,account=core:GetAccountId(id)})
end)
