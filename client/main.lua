local locale = {}
for key,text in pairs(Locales['en-NZ']) do locale[key]=text end
for key,text in pairs(Locales[Config.Language] or {}) do locale[key]=text end

local open,dialog = false,nil
Admin = {Locale=locale}

function Admin.Notify(key,kind)
    if GetResourceState('ewe-ui') == 'started' then
        exports['ewe-ui']:Notify({title=locale.TITLE,message=locale[key],type=kind or 'error'})
    else
        print(('EWE admin: %s'):format(locale[key] or key))
    end
end

local ui=exports['ewe-ui']

local function close()
    if not open then return end
    open,dialog,Admin.browsing=false,nil,false
    Admin.EndModifications()
    Admin.ClearMenu()
    if GetResourceState('ewe-ui')=='started' then ui:CloseUI() end
end

Admin.Close = close

RegisterCommand(Config.Command,function()
    if open then return close() end
    if GetResourceState('ewe-ui')=='started' and not Admin.busy and not IsNuiFocused() and exports['ewe-core']:IsReady() then
        TriggerServerEvent('ewe:admin:request','open',{})
    end
end,false)
RegisterKeyMapping(Config.Command,locale.TITLE,'keyboard',Config.Keybind)

-- ewe-ui owns focus until the dialog resolves. A closed menu invalidates its pending result.
function Admin.Dialog(data)
    if not open or dialog then return false end
    local target,plateVehicle
    local field = data.fields and data.fields[1]
    if field and field.source == 'changePlate' then
        local ped = PlayerPedId()
        local vehicle = GetVehiclePedIsIn(ped,false)
        if vehicle == 0 or GetPedInVehicleSeat(vehicle,-1) ~= ped or not NetworkGetEntityIsNetworked(vehicle) then
            Admin.Notify('PLATE_DRIVER')
            return false
        end
        plateVehicle = VehToNet(vehicle)
        field.value = (GetVehicleNumberPlateText(vehicle) or ''):match('^%s*(.-)%s*$')
    elseif field and field.source == 'deleteVehicle' then
        local err
        target,err = Admin.DeleteTarget()
        if not target then
            Admin.Notify(err)
            return false
        end
    end
    dialog = data
    Admin.browsing=false
    ui:CloseUI()
    local ok,result = pcall(function()
        Wait(0)
        if dialog~=data then return false end
        if data.composer then return ui:AnnouncementDialog(data) end
        for _,field in ipairs(data.fields or {}) do
            if field.source == 'vehicles' then field.options = Admin.VehicleOptions() end
        end
        if dialog ~= data then return false end
        if field and field.source=='confirm' then
            return exports['ewe-ui']:AlertDialog({title=data.title,message=data.message,confirm=data.confirm,cancel=data.cancel}) and {true} or false
        end
        if target then
            return exports['ewe-ui']:AlertDialog({
                title=locale.DELETE_VEHICLE, confirm=locale.DELETE, cancel=locale.CANCEL,
                message=locale.DELETE_CONFIRM:format(target.label,target.plate)
            })
        end
        return exports['ewe-ui']:InputDialog(data)
    end)
    if dialog ~= data then return false end
    dialog = nil
    if not ok then
        print(('EWE admin input failed: %s'):format(result))
        Admin.Notify('FAILED')
    elseif result and plateVehicle then
        TriggerServerEvent('ewe:admin:request','changePlate',{net=plateVehicle,previous=field.value,plate=result[1]})
    elseif result and target then
        local current,err = Admin.DeleteTarget()
        if current and current.entity == target.entity and current.net == target.net
            and current.model == target.model and current.plate == target.plate then
            close()
            TriggerServerEvent('ewe:admin:request','deleteVehicle',{net=target.net,model=target.model,plate=target.plate})
            return false
        end
        Admin.Notify(err or 'DELETE_MISSING')
        result = false
    elseif result and field and field.source == 'vehicles' then
        local model,enter,replace = table.unpack(result)
        local kind = Admin.VehicleType(model)
        if kind then
            -- Finish the menu session without taking focus back from the dialog.
            close()
            TriggerServerEvent('ewe:admin:request','vehicle',{model=model,kind=kind,enter=enter,replace=replace})
            return false
        end
        Admin.Notify('INVALID_MODEL')
        result = false
    end
    Admin.browsing=true
    Admin.Render()
    return ok and result or false
end

function Admin.Request(action,d)
    if not open or dialog then return end
    d=d or {}
    d.action=action
    if d.enabled and (d.action=='freezeTime' or d.action=='freezeDate' or d.action=='freezeWeather') then
        local world=Admin.World()
        if d.action=='freezeTime' then
            d.hour,d.minute,d.second=world.hour,world.minute,world.second
        elseif d.action=='freezeDate' then
            d.day,d.month,d.year=world.day,world.month,world.year
        else
            d.weather=world.weather
        end
    end
    TriggerServerEvent('ewe:admin:request',action,d)
end

RegisterNetEvent('ewe:admin:reply',function(kind,data)
    if source ~= 65535 or not exports['ewe-core']:IsReady() then return end
    if Admin.frozen then
        if kind=='spectate' then TriggerServerEvent('ewe:admin:stopWatching') end
        return close()
    end
    if kind == 'open' then
        if GetResourceState('ewe-ui')~='started' or IsNuiFocused() or Admin.busy then return end
        open = true
        Admin.browsing=true
        data.world=Admin.World()
        data.coords=Admin.coords==true
        data.flying = Admin.flying == true
        data.previous = Admin.previous ~= nil
    elseif kind == 'noclip' then
        close()
        return Admin.Flight(data.enabled)
    elseif kind == 'bringSent' then
        close()
        return Admin.Notify('BRING_SENT','success')
    elseif kind == 'plateChanged' then
        Admin.RefreshMods('modify')
        return Admin.Notify('PLATE_CHANGED','success')
    elseif kind == 'deleted' then
        return Admin.Notify('DELETED','success')
    elseif kind == 'resolveVehicle' then
        local vehicleType=Admin.VehicleType(data.model)
        if not vehicleType then return Admin.Notify('INVALID_MODEL') end
        TriggerServerEvent('ewe:admin:request','vehicle',{model=data.model,kind=vehicleType,enter=Config.EnterVehicle})
    elseif kind == 'repair' then
        close()
        return Admin.Repair(data.net)
    elseif kind == 'vehicle' or kind == 'teleport' then
        Admin.StopFlight()
        close()
        if Admin.busy then return end
        if kind == 'vehicle' then return Admin.Vehicle(data) end
        return Admin.Teleport(data)
    elseif kind == 'saved' then
        Admin.Notify('SAVED','success')
    elseif Admin.Handle(kind,data,open) then return
    elseif kind ~= 'players' then
        if kind == 'DENIED' then close() end
        return Admin.Notify(kind)
    end
    if open then Admin.Update(kind,data) end
end)

RegisterNetEvent('ewe:admin:changed',function()
    if source ~= 65535 then return end
    close()
    Admin.StopFlight()
    Admin.Reset()
    Admin.Notify('CHANGED','info')
end)

AddEventHandler('onClientResourceStop',function(name)
    if name == 'ewe-ui' then
        close()
        Admin.coords=false
        return
    end
    if name ~= GetCurrentResourceName() then return end
    close()
    Admin.StopFlight()
    Admin.Reset()
end)
