OrchardProductCrate = {}

OrchardProductCrate.BREAK_FORCE_FACTOR = 4

function OrchardProductCrate.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(FillUnit, specializations) and SpecializationUtil.hasSpecialization(Pallet, specializations)
end

function OrchardProductCrate.registerFunctions(vehicleType)
    SpecializationUtil.registerFunction(vehicleType, "getHandsJointBreakForceFactor", OrchardProductCrate.getHandsJointBreakForceFactor)
end

function OrchardProductCrate:getHandsJointBreakForceFactor()
    return OrchardProductCrate.BREAK_FORCE_FACTOR
end
