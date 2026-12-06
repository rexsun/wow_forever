local _,YUI=...
YUI=_G.YUI or YUI
if not YUI or not YUI.IsForever or YUI.QuestItemData then return end

local Data={}
YUI.QuestItemData=Data

function Data.ClientBuild()
    local security=YUI.API and YUI.API.Security
    if not security or type(GetBuildInfo)~="function" then return end
    local version,build=GetBuildInfo()
    version,build=security.SafeString(version),security.SafeString(build)
    if version and build then return version.."."..build end
end

local function ParseBuild(value)
    if type(value)=="string" then return value:match("^(%d+%.%d+)%.%d+%.(%d+)$") end
end

function Data.IsCompatible(sourceBuild,clientBuild)
    local sourceBranch,sourceNumber=ParseBuild(sourceBuild)
    local clientBranch,clientNumber=ParseBuild(clientBuild)
    return sourceBranch~=nil and sourceBranch==clientBranch and tonumber(sourceNumber)<=tonumber(clientNumber)
end
