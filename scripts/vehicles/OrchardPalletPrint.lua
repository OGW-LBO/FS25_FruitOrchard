OrchardPalletPrint = {}

function OrchardPalletPrint.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(Pallet, specializations)
end

function OrchardPalletPrint.initSpecialization()
    local schema = Vehicle.xmlSchema
    schema:setXMLSpecializationType("OrchardPalletPrint")
    schema:register(XMLValueType.FILENAME, "vehicle.orchardPalletPrint#diffuse", "Own print for the goods on a base game pallet")
    schema:register(XMLValueType.FILENAME, "vehicle.orchardPalletPrint#specular", "Gloss of the own print")
    schema:setXMLSpecializationType()
end

function OrchardPalletPrint.registerEventListeners(vehicleType)
    SpecializationUtil.registerEventListener(vehicleType, "onLoad", OrchardPalletPrint)
end

function OrchardPalletPrint:onLoad(savegame)
    if not self.isClient or g_dedicatedServer ~= nil then
        return
    end

    local diffuse = self.xmlFile:getValue("vehicle.orchardPalletPrint#diffuse", nil, self.baseDirectory)
    local specular = self.xmlFile:getValue("vehicle.orchardPalletPrint#specular", nil, self.baseDirectory)
    if diffuse == nil or specular == nil then
        return
    end

    for _, content in ipairs(self.spec_pallet.contents) do
        for _, object in ipairs(content.objects) do
            OrchardPalletPrint.applyToShapes(object.node, object.tensionBeltNode, diffuse, specular)
        end
    end
end

function OrchardPalletPrint.applyToShapes(node, ignoredNode, diffuse, specular)
    if node ~= ignoredNode and getHasClassId(node, ClassIds.SHAPE) then
        local materialId = setMaterialDiffuseMapFromFile(getMaterial(node, 0), diffuse, true, true, false)
        materialId = setMaterialGlossMapFromFile(materialId, specular, true, false, false)
        setMaterial(node, materialId, 0)
    end

    for i = 0, getNumOfChildren(node) - 1 do
        OrchardPalletPrint.applyToShapes(getChildAt(node, i), ignoredNode, diffuse, specular)
    end
end
