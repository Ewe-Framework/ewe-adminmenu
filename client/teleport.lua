function Admin.Teleport(d)
    Admin.busy=true
    local ok,result=exports['ewe-core']:TeleportPlayer(d)
    Admin.busy=false
    if ok then Admin.previous=result else Admin.Notify(result) end
end
