if not lib.checkDependency('ox_lib', '3.30.0', true) then return end

lib.locale()

local utils = require 'client.utils'
local state = require 'client.state'
local options = require 'client.api'.getTargetOptions()

require 'client.debug'
require 'client.defaults'
require 'client.compat.qtarget'

local SendNuiMessage = SendNuiMessage
local GetEntityCoords = GetEntityCoords
local GetEntityType = GetEntityType
local HasEntityClearLosToEntity = HasEntityClearLosToEntity
local GetEntityBoneIndexByName = GetEntityBoneIndexByName
local GetEntityBonePosition_2 = GetEntityBonePosition_2
local GetEntityModel = GetEntityModel
local DoesEntityExist = DoesEntityExist
local SetEntityAlpha = SetEntityAlpha
local ResetEntityAlpha = ResetEntityAlpha
local IsDisabledControlJustPressed = IsDisabledControlJustPressed
local DisableControlAction = DisableControlAction
local DisablePlayerFiring = DisablePlayerFiring
local GetModelDimensions = GetModelDimensions
local GetOffsetFromEntityInWorldCoords = GetOffsetFromEntityInWorldCoords
local GetActiveScreenResolution = GetActiveScreenResolution
local GetNuiCursorPosition = GetNuiCursorPosition
local GetGameplayCamCoord = GetGameplayCamCoord
local GetGameplayCamRot = GetGameplayCamRot
local GetGameplayCamFov = GetGameplayCamFov
local StartShapeTestRay = StartShapeTestRay
local GetShapeTestResult = GetShapeTestResult
local rad = math.rad
local cos = math.cos
local sin = math.sin
local currentTarget = {}
local targetLocked = false 
local currentMenu
local menuChanged
local menuHistory = {}
local nearbyZones
local expandedSubmenus = {} -- Track expanded submenus by option path
local menuVisible = false

-- Toggle ox_target, instead of holding the hotkey
local toggleHotkey = GetConvarInt('ox_target:toggleHotkey', 0) == 1
local mouseButton = GetConvarInt('ox_target:leftClick', 1) == 1 and 24 or 25
local debug = GetConvarInt('ox_target:debug', 0) == 1
local vec0 = vec3(0, 0, 0)

local function getCameraVectors()
    local rot = GetGameplayCamRot(2)
    local radX = rad(rot.x)
    local radZ = rad(rot.z)
    local cosX = cos(radX)
    local sinX = sin(radX)
    local cosZ = cos(radZ)
    local sinZ = sin(radZ)

    local forward = vec3(-sinZ * cosX, cosZ * cosX, sinX)
    local right = vec3(cosZ, sinZ, 0.0)
    local up = vec3(-sinX * sinZ, -sinX * cosZ, cosX)

    return forward, right, up
end

---@param flag number
---@param maxDistance number
---@return boolean, number, vector3
local function raycastFromCursor(flag, maxDistance)
    local resX, resY = GetActiveScreenResolution()
    local cursorX, cursorY = GetNuiCursorPosition()

    
    if not cursorX or not cursorY or (cursorX == 0 and cursorY == 0) then
        return lib.raycast.fromCamera(flag, 4, maxDistance)
    end

    local camPos = GetGameplayCamCoord()
    local forward, right, up = getCameraVectors()
    local fov = GetGameplayCamFov()
    local aspect = resX / resY

    local nx = (cursorX / resX - 0.5) * 2.0
    local ny = (0.5 - cursorY / resY) * 2.0

    local tanFov = math.tan(rad(fov / 2))
    local dx = nx * tanFov * aspect
    local dy = ny * tanFov

    local dir = forward + right * dx + up * dy
    dir = dir / #(dir)

    local dest = camPos + dir * maxDistance

    local rayHandle = StartShapeTestRay(camPos.x, camPos.y, camPos.z, dest.x, dest.y, dest.z, flag, cache.ped, 0)
    local _, hit, endCoords, _, entityHit = GetShapeTestResult(rayHandle)

    return hit == 1, entityHit or 0, endCoords or vec0
end

---@param option OxTargetOption
---@param distance number
---@param endCoords vector3
---@param entityHit? number
---@param entityType? number
---@param entityModel? number | false
local function shouldHide(option, distance, endCoords, entityHit, entityType, entityModel)
    if option.menuName ~= currentMenu then
        return true
    end

    
    if entityHit and entityHit > 0 and DoesEntityExist(entityHit) then
        if entityType == 1 or entityType == 2 then 
            local entityCoords = GetEntityCoords(entityHit)
            local playerCoords = GetEntityCoords(cache.ped)
            local currentDistance = #(playerCoords - entityCoords)
            
            if currentDistance > (option.distance or 7) then
                return true
            end
        else
            
            if distance > (option.distance or 7) then
                return true
            end
        end
    else
        
        if distance > (option.distance or 7) then
            return true
        end
    end

    if option.groups and not utils.hasPlayerGotGroup(option.groups) then
        return true
    end

    if option.items and not utils.hasPlayerGotItems(option.items, option.anyItem) then
        return true
    end

    local bone = entityModel and option.bones or nil

    if bone then
        ---@cast entityHit number
        ---@cast entityType number
        ---@cast entityModel number

        local _type = type(bone)

        if _type == 'string' then
            local boneId = GetEntityBoneIndexByName(entityHit, bone)

            if boneId ~= -1 and #(endCoords - GetEntityBonePosition_2(entityHit, boneId)) <= 2 then
                bone = boneId
            else
                return true
            end
        elseif _type == 'table' then
            local closestBone, boneDistance

            for j = 1, #bone do
                local boneId = GetEntityBoneIndexByName(entityHit, bone[j])

                if boneId ~= -1 then
                    local dist = #(endCoords - GetEntityBonePosition_2(entityHit, boneId))

                    if dist <= (boneDistance or 1) then
                        closestBone = boneId
                        boneDistance = dist
                    end
                end
            end

            if closestBone then
                bone = closestBone
            else
                return true
            end
        end
    end

    local offset = entityModel and option.offset or nil

    if offset then
        ---@cast entityHit number
        ---@cast entityType number
        ---@cast entityModel number

        if not option.absoluteOffset then
            local min, max = GetModelDimensions(entityModel)
            offset = (max - min) * offset + min
        end

        offset = GetOffsetFromEntityInWorldCoords(entityHit, offset.x, offset.y, offset.z)

        if #(endCoords - offset) > (option.offsetSize or 1) then
            return true
        end
    end

    if option.canInteract then
        local success, resp = pcall(option.canInteract, entityHit, distance, endCoords, option.name, bone)
        return not success or not resp
    end
end

local function startTargeting()
    if state.isDisabled() or state.isActive() or IsNuiFocused() or IsPauseMenuActive() then return end

    state.setActive(true)
    
    state.setNuiFocus(true, true)

    local flag = 511
    local hit, entityHit, endCoords, distance, lastEntity, entityType, entityModel, hasTarget, zonesChanged
    local zones = {}

    CreateThread(function()
        local dict, texture = utils.getTexture()
        local lastCoords

        while state.isActive() do
            lastCoords = endCoords == vec0 and lastCoords or endCoords or vec0

            if debug then
                DrawMarker(28, lastCoords.x, lastCoords.y, lastCoords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.2, 0.2,
                    0.2,
                    ---@diagnostic disable-next-line: param-type-mismatch
                    255, 42, 24, 100, false, false, 0, true, false, false, false)
            end

            utils.drawZoneSprites(dict, texture)
            DisablePlayerFiring(cache.playerId, true)
            DisableControlAction(0, 25, true)
            DisableControlAction(0, 140, true)
            DisableControlAction(0, 141, true)
            DisableControlAction(0, 142, true)

            
            if not state.isNuiFocused() then
                state.setNuiFocus(true, true)
            end

            DisableControlAction(0, 1, true)
            DisableControlAction(0, 2, true)

            Wait(0)
        end

        SetStreamedTextureDictAsNoLongerNeeded(dict)
    end)

    while state.isActive() do
        if not state.isNuiFocused() and lib.progressActive() then
            state.setActive(false)
            break
        end

        local playerCoords = GetEntityCoords(cache.ped)
        
        
        if targetLocked and currentTarget.entity and currentTarget.entity > 0 and DoesEntityExist(currentTarget.entity) then
            
            entityHit = currentTarget.entity
            entityType = currentTarget.entityType or 0
            if entityHit > 0 then
                local success, result = pcall(GetEntityModel, entityHit)
                entityModel = success and result or nil
                endCoords = GetEntityCoords(entityHit)
                distance = #(playerCoords - endCoords)
            end
        else
            
            hit, entityHit, endCoords = raycastFromCursor(flag, 20.0)
            distance = #(playerCoords - endCoords)

            if entityHit ~= 0 and entityHit ~= lastEntity then
                local success, result = pcall(GetEntityType, entityHit)
                entityType = success and result or 0
            end

            if entityType == 0 then
                local _flag = flag == 511 and 26 or 511
                local _hit, _entityHit, _endCoords = raycastFromCursor(_flag, 20.0)
                local _distance = #(playerCoords - _endCoords)

                if _distance < distance then
                    flag, hit, entityHit, endCoords, distance = _flag, _hit, _entityHit, _endCoords, _distance

                    if entityHit ~= 0 then
                        local success, result = pcall(GetEntityType, entityHit)
                        entityType = success and result or 0
                    end
                end
            end

           
            if (not entityType or entityType == 0 or entityHit == 0) then
                if cache.vehicle and DoesEntityExist(cache.vehicle) then
                    
                    entityHit = cache.vehicle
                    entityType = 2
                    local success, result = pcall(GetEntityModel, entityHit)
                    entityModel = success and result or nil
                    
                    endCoords = GetEntityCoords(cache.vehicle)
                    
                    distance = 0.0
                   
                    newOptions = true
                end
                
            end
        end

        nearbyZones, zonesChanged = utils.getNearbyZones(playerCoords)

        local entityChanged = entityHit ~= lastEntity
        local newOptions = (zonesChanged or entityChanged or menuChanged) and true

        if entityHit > 0 and entityChanged then
            currentMenu = nil

            if flag ~= 511 then
                local success, hasLos = pcall(HasEntityClearLosToEntity, entityHit, cache.ped, 7)
                entityHit = (success and hasLos) and entityHit or 0
            end

           
            if lastEntity and DoesEntityExist(lastEntity) then
                ResetEntityAlpha(lastEntity)
                end

            
            if entityHit > 0 and DoesEntityExist(entityHit) then
                SetEntityAlpha(entityHit, 150, false)
            end

            if entityHit > 0 then
                local success, result = pcall(GetEntityModel, entityHit)
                entityModel = success and result
            end
        end

        
        if entityChanged then
            if lastEntity and DoesEntityExist(lastEntity) then
                ResetEntityAlpha(lastEntity)
            end
        end

        if newOptions and entityModel and entityHit > 0 then
            options:set(entityHit, entityType, entityModel)
        end

        lastEntity = entityHit
        
        if not targetLocked then
        currentTarget.entity = entityHit
        currentTarget.coords = endCoords
        currentTarget.distance = distance
            currentTarget.entityType = entityType
            currentTarget.entityModel = entityModel
        end
        local hidden = 0
        local totalOptions = 0

       
        local function checkSubmenuOptions(submenu, dist, endCoords, entityHit, entityType, entityModel)
            if not submenu or type(submenu) ~= 'table' then return 0, 0 end
            
            local submenuHidden = 0
            local submenuTotal = 0
            
            for i = 1, #submenu do
                local submenuOption = submenu[i]
                submenuTotal += 1
                
                local hide = shouldHide(submenuOption, dist, endCoords, entityHit, entityType, entityModel)
                
                if submenuOption.hide ~= hide then
                    submenuOption.hide = hide
                    newOptions = true
                end
                
                if hide then
                    submenuHidden += 1
                end
                
                
                if submenuOption.submenu then
                    local nestedHidden, nestedTotal = checkSubmenuOptions(submenuOption.submenu, dist, endCoords, entityHit, entityType, entityModel)
                    submenuHidden += nestedHidden
                    submenuTotal += nestedTotal
                end
            end
            
            return submenuHidden, submenuTotal
        end

        for k, v in pairs(options) do
            local optionCount = #v
            local dist = k == '__global' and 0 or distance
            totalOptions += optionCount

            for i = 1, optionCount do
                local option = v[i]
                local hide = shouldHide(option, dist, endCoords, entityHit, entityType, entityModel)

                if option.hide ~= hide then
                    option.hide = hide
                    newOptions = true
                end

                if hide then hidden += 1 end
                
                
                if option.submenu then
                    local submenuHidden, submenuTotal = checkSubmenuOptions(option.submenu, dist, endCoords, entityHit, entityType, entityModel)
                    hidden += submenuHidden
                    totalOptions += submenuTotal
                end
            end
        end

        if zonesChanged then table.wipe(zones) end

        for i = 1, #nearbyZones do
            local zoneOptions = nearbyZones[i].options
            local optionCount = #zoneOptions
            totalOptions += optionCount
            zones[i] = zoneOptions

            for j = 1, optionCount do
                local option = zoneOptions[j]
                local hide = shouldHide(option, distance, endCoords, entityHit)

                if option.hide ~= hide then
                    option.hide = hide
                    newOptions = true
                end

                if hide then hidden += 1 end
                
                
                if option.submenu then
                    local submenuHidden, submenuTotal = checkSubmenuOptions(option.submenu, distance, endCoords, entityHit)
                    hidden += submenuHidden
                    totalOptions += submenuTotal
                end
            end
        end

        
        menuChanged = false

        if toggleHotkey and IsPauseMenuActive() then
            state.setActive(false)
        end

        if not hasTarget or hasTarget == 1 then
            flag = flag == 511 and 26 or 511
        end

        Wait(hit and 50 or 100)
    end

    if lastEntity and DoesEntityExist(lastEntity) then
        ResetEntityAlpha(lastEntity)
    end

    state.setNuiFocus(false)
    SendNuiMessage('{"event": "visible", "state": false}')
    table.wipe(currentTarget)
    targetLocked = false
    options:wipe()
    table.wipe(expandedSubmenus)

    if nearbyZones then table.wipe(nearbyZones) end
end

do
    ---@type KeybindProps
    local keybind = {
        name = 'ox_target',
        defaultKey = GetConvar('ox_target:defaultHotkey', 'LMENU'),
        defaultMapper = 'keyboard',
        description = locale('toggle_targeting'),
    }

    if toggleHotkey then
        function keybind:onPressed()
            if state.isActive() then
                return state.setActive(false)
            end

            return startTargeting()
        end
    else
        keybind.onPressed = startTargeting

        function keybind:onReleased()
            state.setActive(false)
        end
    end

    lib.addKeybind(keybind)
end

---@generic T
---@param option T
---@param server? boolean
---@return T
local function getResponse(option, server)
    local response = table.clone(option)
    local entity = currentTarget.entity
    response.entity = entity
    response.zone = currentTarget.zone
    
    
    if entity and entity > 0 and DoesEntityExist(entity) then
        local entityCoords = GetEntityCoords(entity)
        local playerCoords = GetEntityCoords(cache.ped)
        response.coords = entityCoords
        response.distance = #(playerCoords - entityCoords)
    else
        
        response.coords = currentTarget.coords
        response.distance = currentTarget.distance
    end

    if server then
        response.entity = response.entity ~= 0 and NetworkGetEntityIsNetworked(response.entity) and
            NetworkGetNetworkIdFromEntity(response.entity) or 0
    end

    response.icon = nil
    response.groups = nil
    response.items = nil
    response.canInteract = nil
    response.onSelect = nil
    response.export = nil
    response.event = nil
    response.serverEvent = nil
    response.command = nil

    return response
end

-- Helper function to find submenu option recursively
local function findSubmenuOption(parentOption, submenuPath)
    if not parentOption or not parentOption.submenu or not submenuPath then
        return nil
    end
    
    local pathParts = {}
    for part in string.gmatch(submenuPath, "([^_]+)") do
        local index = tonumber(part)
        if index then
            table.insert(pathParts, index + 1) -- Convert to 1-based index
        end
    end
    
    local currentOption = parentOption
    for i = 1, #pathParts do
        if currentOption.submenu and currentOption.submenu[pathParts[i]] then
            currentOption = currentOption.submenu[pathParts[i]]
        else
            return nil
        end
    end
    
    return currentOption
end


RegisterNUICallback('requestTarget', function(data, cb)
    local cursorX = data.cursor and data.cursor.x or 0.5
    local cursorY = data.cursor and data.cursor.y or 0.5
    
    
    local flag = 511
    local hit, entityHit, endCoords = raycastFromCursor(flag, 20.0)
    
    if not hit or entityHit == 0 then
        local _flag = flag == 511 and 26 or 511
        hit, entityHit, endCoords = raycastFromCursor(_flag, 20.0)
        if hit then flag = _flag end
    end
    
    local playerCoords = GetEntityCoords(cache.ped)
    local distance = #(playerCoords - endCoords)
    
    local entityType = 0
    local entityModel = nil
    
    if entityHit > 0 then
        local success, result = pcall(GetEntityType, entityHit)
        entityType = success and result or 0
        
        if entityType > 0 then
            local success2, result2 = pcall(GetEntityModel, entityHit)
            entityModel = success2 and result2 or nil
        end
    end
    
    
    if (entityType == 0 or entityHit == 0) then
        if cache.vehicle and DoesEntityExist(cache.vehicle) then
            
            entityHit = cache.vehicle
            entityType = 2
            local success, result = pcall(GetEntityModel, entityHit)
            entityModel = success and result or nil
            
            endCoords = GetEntityCoords(cache.vehicle)
            
            distance = 0.0
        else
            
            entityHit = cache.ped
            entityType = 1
            
            local success, result = pcall(GetEntityModel, entityHit)
            entityModel = success and result or nil
        end
    end
    
    
    if nearbyZones and #nearbyZones > 0 and zonesChanged then
        print('^3[DEBUG] Zones détectées:', #nearbyZones)
        for i, zone in ipairs(nearbyZones) do
            print('^3- Zone ' .. i .. ':', zone.name or zone.id or 'unnamed', '- Distance:', zone.distance or 'unknown')
        end
    end
    
    
    if entityModel and entityHit > 0 then
        options:set(entityHit, entityType, entityModel)
    end
    
    local hidden = 0
    local totalOptions = 0
    local zones = {}
    
    for k, v in pairs(options) do
        local optionCount = #v
        local dist = k == '__global' and 0 or distance
        totalOptions += optionCount
        
        for i = 1, optionCount do
            local option = v[i]
            local hide = shouldHide(option, dist, endCoords, entityHit, entityType, entityModel)
            option.hide = hide
            if hide then hidden += 1 end
        end
    end
    
    for i = 1, #nearbyZones do
        local zone = nearbyZones[i]
        local zoneOptions = zone.options
        local optionCount = #zoneOptions
        totalOptions += optionCount
        zones[i] = zoneOptions

        
        local zoneDistance = zone.distance or #(playerCoords - zone.coords)

        for j = 1, optionCount do
            local option = zoneOptions[j]
            local hide = shouldHide(option, zoneDistance, zone.coords, entityHit)
            option.hide = hide
            if hide then hidden += 1 end
        end
    end
    
    local availableOptions = totalOptions - hidden

    
    if availableOptions > 0 then
        print('^3[DEBUG] Résumé - Total options:', totalOptions, '- Masquées:', hidden, '- Disponibles:', availableOptions)
    end

    if availableOptions > 0 then
        
        targetLocked = true
        currentTarget.entity = entityHit
        currentTarget.coords = endCoords
        currentTarget.distance = distance
        currentTarget.entityType = entityType
        currentTarget.entityModel = entityModel
        
       
        nearbyZones = nearbyZonesCheck
        
        
        if entityHit > 0 and DoesEntityExist(entityHit) then
            SetEntityAlpha(entityHit, 150, false)
        end
        
        
        local response = {
            success = true,
            options = options,
            zones = zones,
            expandedSubmenus = expandedSubmenus,
        }
        
        cb(response)
    else
        cb({ success = false })
    end
end)


RegisterNUICallback('closeTarget', function(data, cb)
    cb(1)
    
    
    if currentTarget.entity and DoesEntityExist(currentTarget.entity) then
        ResetEntityAlpha(currentTarget.entity)
    end
    
    
    targetLocked = false
    
    options:wipe()
    table.wipe(expandedSubmenus)
end)

RegisterNUICallback('select', function(data, cb)
    cb(1)

    local zone = data[3] and nearbyZones and nearbyZones[data[3]]
    local submenuPath = data[4] -- Optional submenu path

    ---@type OxTargetOption?
    local option = nil
    
   
    if zone and zone.options and zone.options[data[2]] then
        option = zone.options[data[2]]
    elseif data[1] and options[data[1]] and options[data[1]][data[2]] then
        option = options[data[1]][data[2]]
    end

    
    if option and submenuPath then
        option = findSubmenuOption(option, submenuPath)
    end

    if option then
        
        if option.submenu and type(option.submenu) == 'table' and #option.submenu > 0 and not submenuPath then
            local optionPath = string.format('%s_%s_%s', data[1] or 'zone', data[2], data[3] or '')
            
            if expandedSubmenus[optionPath] then
                
                expandedSubmenus[optionPath] = nil
            else
                
                expandedSubmenus[optionPath] = true
            end
            
            menuChanged = true
            return
        end

        if option.openMenu then
            local menuDepth = #menuHistory

            if option.name == 'builtin:goback' then
                option.menuName = option.openMenu
                option.openMenu = menuHistory[menuDepth]

                if menuDepth > 0 then
                    menuHistory[menuDepth] = nil
                end
            else
                menuHistory[menuDepth + 1] = currentMenu
            end

            menuChanged = true
            currentMenu = option.openMenu ~= 'home' and option.openMenu or nil

            options:wipe()
        end
        

        currentTarget.zone = zone?.id

        
        if option.onSelect then
            option.onSelect(option.qtarget and currentTarget.entity or getResponse(option))
        elseif option.export then
            exports[option.resource or zone.resource][option.export](nil, getResponse(option))
        elseif option.event then
            TriggerEvent(option.event, getResponse(option))
        elseif option.serverEvent then
            TriggerServerEvent(option.serverEvent, getResponse(option, true))
        elseif option.command then
            ExecuteCommand(option.command)
        elseif option.interaction then
            
            local response = getResponse(option)

            
            if zone then
                
                

                

                
                TriggerEvent('ox_target:zone_interaction', {
                    zoneId = zone.id,
                    zoneName = zone.name,
                    optionName = option.name,
                    coords = response.coords,
                    distance = response.distance,
                    entity = response.entity
                })
            else
                

                
                TriggerEvent('ox_target:global_interaction', {
                    optionName = option.name,
                    coords = response.coords,
                    distance = response.distance,
                    entity = response.entity
                })
            end
        end

        if option.menuName == 'home' then return end
        
        
        CreateThread(function()
            Wait(150) 
            
            
            if state.isActive() then
                
                SendNuiMessage('{"event": "closeMenu"}')
                
        state.setActive(false)
            end
        end)
    end

    
end)
