local function clamp(value, min, max)
    return math.min(math.max(value, min), max)
end

local function isOutside(pos, rect)
    return pos.x < rect.x or pos.x > rect.x + rect.w or
            pos.y < rect.y or pos.y > rect.y + rect.h
end

-- Source - https://stackoverflow.com/a/25594410
-- Posted by Trey Reynolds
-- Retrieved 2026-12-26, License - CC BY-SA 3.0
local function bitXor(a,b)
    local p,c=1,0
    while a>0 and b>0 do
        local ra,rb=a%2,b%2
        if ra~=rb then c=c+p end
        a,b,p=(a-ra)/2,(b-rb)/2,p*2
    end
    if a<b then a=b end
    while a>0 do
        local ra=a%2
        if ra>0 then c=c+p end
        a,p=(a-ra)/2,p*2
    end
    return c
end


return {
    clamp = clamp,
    isOutside = isOutside,
    bitXor = bitXor,
}
