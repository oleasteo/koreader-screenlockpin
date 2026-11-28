local PinValidators = {}
local validators = {}

function PinValidators.add(validator)
    assert(type(validator) == "function", "PIN validator must be a function")
    table.insert(validators, validator)
end

function PinValidators.isValid(pin)
    for _, validator in ipairs(validators) do
        if validator(pin) then return true end
    end
    return false
end

return PinValidators
