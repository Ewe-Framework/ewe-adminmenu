local core=exports['ewe-core']
local session

local function valid(s)
    return DoesEntityExist(s.vehicle) and VehToNet(s.vehicle)==s.net and NetworkHasControlOfEntity(s.vehicle)
end

function Admin.EndModifications()
    local s=session
    session=nil
    if s then TriggerServerEvent('ewe:admin:endModifications') end
end

function Admin.RefreshMods(kind)
    if not session or not valid(session) then return end
    local v=session.vehicle
    local plate=(GetVehicleNumberPlateText(v) or ''):match('^%s*(.-)%s*$')
    Admin.Update(kind,{net=session.net,plate=plate,options=core:GetVehicleModOptions(v)})
end

function Admin.Modify(kind,d)
    local ped=PlayerPedId()
    local v=GetVehiclePedIsIn(ped,false)
    if v==0 or VehToNet(v)~=d.net or GetPedInVehicleSeat(v,-1)~=ped or not NetworkHasControlOfEntity(v) then
        Admin.Close()
        return Admin.Notify('MODIFY_DRIVER')
    end
    if kind=='mods' then
        local s={vehicle=v,net=d.net}
        session=s
        CreateThread(function()
            while session==s do
                if not valid(s) or GetPedInVehicleSeat(v,-1)~=PlayerPedId() then
                    Admin.Close()
                    break
                end
                Wait(200)
            end
        end)
    else
        local ok
        if d.key=='max' then ok=core:MaxVehiclePerformance(v)
        elseif d.key=='stock' then ok=core:ResetVehicleMods(v)
        elseif type(d.key)=='string' and (d.key=='wheelType' or d.key=='tint' or d.key=='livery' or d.key:match('^mod%d+$')) then
            ok=core:SetAvailableVehicleMod(v,d.key,d.value)
        else ok=core:SetVehicleMod(v,d.key,d.value) end
        if not ok then Admin.Notify('FAILED') end
    end
    if not session or session.vehicle~=v then return end
    Admin.RefreshMods(kind)
end
