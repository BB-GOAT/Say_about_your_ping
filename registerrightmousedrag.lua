---@param widget table 已挂载到 Screen 子树并完成缩放设置的控件
---@param options table position 为可移动区域中 0~1 的位置百分比，bounds 为未缩放的边界表或返回 xmin, ymin, xmax, ymax 的函数，padding 为像素间距，onsave 接收位置百分比
---@return table binding 提供 SetPosition、ClampPosition、Stop 和 Unregister，同一控件注册一次
function RegisterRightMouseDrag(widget, options) -- 使用可移动区域的百分比统一定位和保存
    local binding = {}
    local padding = options.padding or 8
    local screen = widget:GetParentScreen()
    local position_x, position_y = options.position.x, options.position.y
    local movehandler, mousehandler
    local hover_offset
    local old_OnMouseButton = widget.OnMouseButton
    local old_OnGainFocus = widget.OnGainFocus
    local old_OnShow = widget.OnShow
    local old_OnHide = widget.OnHide
    local old_Kill = widget.Kill

    -- 与原版滚动条一样，通过局部位移和屏幕位移取得实际缩放
    local function GetCoordinates(target)
        local pos = target:GetPosition()
        local world_pos = target:GetWorldPosition()
        target:SetPosition(pos.x + 1, pos.y + 1, pos.z)
        local offset_pos = target:GetWorldPosition()
        target:SetPosition(pos)
        local sx, sy = offset_pos.x - world_pos.x, offset_pos.y - world_pos.y
        local local_sx, local_sy = target:GetLooseScale()
        return pos, world_pos, Vector3(sx * local_sx, sy * local_sy, 1), sx, sy
    end

    local function SetScreenPosition(target, x, y)
        local pos, world_pos, _, sx, sy = GetCoordinates(target)
        target:SetPosition(pos.x + (x - world_pos.x) / sx, pos.y + (y - world_pos.y) / sy, pos.z)
    end

    local function GetAxisPosition(value, lower, upper)
        if lower > upper then
            return (lower + upper) / 2 -- 控件大于可用视口时居中
        end
        return lower + value * (upper - lower)
    end

    -- 拖动时从屏幕坐标更新百分比，其余刷新只按百分比重绘
    local function UpdatePosition(mouse_x, mouse_y)
        local xmin, ymin, xmax, ymax
        if type(options.bounds) == "function" then
            xmin, ymin, xmax, ymax = options.bounds(widget)
        else
            xmin, ymin, xmax, ymax = unpack(options.bounds)
        end
        local pos, world_pos, scale, sx, sy = GetCoordinates(widget)
        local width, height = TheSim:GetScreenSize()
        local left, right = padding - xmin * scale.x, width - padding - xmax * scale.x
        local bottom, top = padding - ymin * scale.y, height - padding - ymax * scale.y
        if mouse_x then
            -- 暂时容不下控件的轴保留原比例，窗口放大后恢复
            if right > left then
                position_x = math.clamp((mouse_x - left) / (right - left), 0, 1)
            end
            if top > bottom then
                position_y = math.clamp((mouse_y - bottom) / (top - bottom), 0, 1)
            end
        end
        local world_x = GetAxisPosition(position_x, left, right)
        local world_y = GetAxisPosition(position_y, bottom, top)
        widget:SetPosition(pos.x + (world_x - world_pos.x) / sx, pos.y + (world_y - world_pos.y) / sy, pos.z)
        return { x = position_x, y = position_y }
    end

    ---@param x number 从左到右为 0~1
    ---@param y number 从下到上为 0~1
    function binding:SetPosition(x, y)
        position_x, position_y = math.clamp(x, 0, 1), math.clamp(y, 0, 1)
        return UpdatePosition()
    end

    function binding:ClampPosition()
        return UpdatePosition()
    end

    local function HideHoverText()
        if widget.hovertext_root then
            widget.hovertext_root:Hide()
        end
    end

    local function FinishDrag(released)
        if not movehandler then return end
        movehandler:Remove()
        mousehandler:Remove()
        movehandler, mousehandler = nil, nil

        HideHoverText()
        if released and widget:IsVisible() then
            local position = binding:ClampPosition()
            if widget.focus and widget.hovertext_root and hover_offset then
                local world_pos = widget:GetWorldPosition()
                SetScreenPosition(widget.hovertext_root, world_pos.x + hover_offset.x, world_pos.y + hover_offset.y)
                widget.hovertext_root:Show()
            end
            if options.onsave then
                options.onsave(widget, position)
            end
        end
        hover_offset = nil
    end

    function binding:Stop()
        FinishDrag(false)
    end

    widget.OnMouseButton = function(_self, button, down, x, y)
        if button == MOUSEBUTTON_RIGHT and _self:IsEnabled() and _self:IsVisible() then
            if down and not movehandler then
                binding:ClampPosition()
                local world_pos = _self:GetWorldPosition()
                local grab_x, grab_y = world_pos.x - x, world_pos.y - y
                if _self.hovertext_root then
                    hover_offset = _self.hovertext_root:GetWorldPosition() - world_pos
                end
                HideHoverText()

                movehandler = TheInput:AddMoveHandler(function(mouse_x, mouse_y)
                    if not _self:IsVisible() then
                        binding:Stop()
                        return
                    end
                    UpdatePosition(mouse_x + grab_x, mouse_y + grab_y)
                end)
                -- 鼠标离开被边界挡住的控件后，仍由全局处理器接收右键释放
                mousehandler = TheInput:AddMouseButtonHandler(function(mouse_button, mouse_down, mouse_x, mouse_y)
                    if mouse_button == MOUSEBUTTON_RIGHT and not mouse_down then
                        if _self:IsVisible() then
                            UpdatePosition(mouse_x + grab_x, mouse_y + grab_y)
                        end
                        FinishDrag(true)
                    end
                end)
            end
            return true
        end
        return old_OnMouseButton(_self, button, down, x, y)
    end

    widget.OnGainFocus = function(_self, ...)
        old_OnGainFocus(_self, ...)
        if movehandler then
            HideHoverText()
        end
    end

    widget.OnShow = function(_self, ...)
        old_OnShow(_self, ...)
        binding:ClampPosition()
    end

    widget.OnHide = function(_self, ...)
        binding:Stop()
        HideHoverText()
        return old_OnHide(_self, ...)
    end

    local function RefreshPosition()
        binding:ClampPosition()
    end
    widget.inst:ListenForEvent("refreshhudsize", RefreshPosition, screen.inst)

    function binding:Unregister()
        self:Stop()
        widget.inst:RemoveEventCallback("refreshhudsize", RefreshPosition, screen.inst)
        widget.OnMouseButton = old_OnMouseButton
        widget.OnGainFocus = old_OnGainFocus
        widget.OnShow = old_OnShow
        widget.OnHide = old_OnHide
        widget.Kill = old_Kill
    end

    widget.Kill = function(_self, ...)
        binding:Unregister()
        return old_Kill(_self, ...)
    end

    binding:SetPosition(position_x, position_y)
    return binding
end