local M = {
    Config = {},
    Runtime = {},
    Util = {},
    Json = {},
    World = {},
    JsonFiles = {},
    ActorRegistry = {},
    Assets = {},
    Navigation = {},
    Scene = {},
    SceneIO = {},
    BossUI = {},
    Hel = {},
    BossFight = {},
    Hud = {},
    Summary = {},
    MapFlow = {},
    ModActorEvents = {},
    MenuLayout = {},
}


-- 定义资产路径和事件常量
do
    local Config = M.Config
    Config.MOD_TAG = "[GhostrunnerUGC]"
    Config.LOG_LEVEL = "INFO"
    Config.MOD_ACTOR_CLASS = "/Game/Mods/GhostrunnerUGC/ModActor.ModActor_C"
    Config.EVENT_IMPORT = "LuaImportSceneAssets"
    Config.EVENT_GET_METADATA = "LuaGetSceneMetadata"
    Config.EVENT_SET_METADATA = "LuaSetSceneMetadata"
    Config.EVENT_LIST_FILES = "LuaListSceneJsonFiles"
    Config.EVENT_CLEAR_FILES = "LuaClearSceneJsonFiles"
    Config.EVENT_ADD_FILE = "LuaAddSceneJsonFile"
    Config.EVENT_SET_BOSS_AI = "SetBossAI"
    Config.MAP_UGC_PATH = "/Game/Mods/GhostrunnerUGC/Map_UGC"
    Config.BOSS_TRIGGER_CLASS = "BlueprintGeneratedClass /Game/UserGeneratedContent/CustomAsset/Blueprint/BP_StartBossFight.BP_StartBossFight_C"
    local GamePath = IterateGameDirectories().Game.__absolute_path
    Config.DEFAULT_JSON_PATH = (GamePath:gsub("\\", "/")) .. "/Binaries/Win64/ue4ss/Mods/GhostrunnerUGC/DefalutTest.json"
    Config.FALLBACK_JSON_FOLDER = (GamePath:gsub("\\", "/")) .. "/Content/Paks/GhostrunnerUGC"
end


-- 运行时状态保存
do
    local Runtime = M.Runtime
    Runtime.ModActor = nil
    Runtime.LastMapImportPath = nil
    Runtime.LastMapImportWorld = nil
    Runtime.LastMapImportTime = 0
end


-- 日志、基础函数
do
    local Config = M.Config
    local LogLevel = { DEBUG = 1, INFO = 2, WARN = 3, ERROR = 4 }
    local function WriteLog(Level, Message)
        local Threshold = LogLevel[Config.LOG_LEVEL] or LogLevel.INFO
        if LogLevel[Level] < Threshold then
            return
        end
        Message = tostring(Message)
        if Message:sub(-1) == "." and Message:sub(-3) ~= "..." then
            Message = Message:sub(1, -2)
        elseif Message:sub(-3) == "。" then
            Message = Message:sub(1, -4)
        end
        print(Config.MOD_TAG .. " [" .. Level .. "] " .. Message)
    end
    local function Log(Message)
        WriteLog("INFO", Message)
    end
    local function LogDebug(Message) WriteLog("DEBUG", Message) end
    local function LogWarn(Message) WriteLog("WARN", Message) end
    local function LogError(Message) WriteLog("ERROR", Message) end
    local function AsString(Value)
        if Value == nil then
            return nil
        end
        local T = type(Value)
        if T == "string" then
            return Value
        end
        if T == "userdata" then
            local HasIsValid, IsValid = pcall(function()
                return Value:IsValid()
            end)
            if HasIsValid and IsValid == false then
                return nil
            end
            local Got, Inner = pcall(function()
                return Value:get()
            end)
            if Got and Inner ~= nil and Inner ~= Value then
                local InnerText = AsString(Inner)
                if InnerText ~= nil then
                    return InnerText
                end
            end
            local Ok, Result = pcall(function()
                return Value:ToString()
            end)
            if Ok and type(Result) == "string" then
                return Result
            end
            return nil
        end
        return tostring(Value)
    end
    local function Number(Value, Default)
        local N = tonumber(Value)
        if N == nil then
            return Default or 0
        end
        return N
    end
    local function CleanPath(Path)
        if type(Path) ~= "string" then
            return Path
        end
        Path = Path:gsub("^%s+", ""):gsub("%s+$", "")
        if #Path >= 2 then
            local First = Path:sub(1, 1)
            local Last = Path:sub(-1)
            if (First == "\"" and Last == "\"") or (First == "\'" and Last == "\'") then
                Path = Path:sub(2, -2)
            end
        end
        return (Path:gsub("^%s+", ""):gsub("%s+$", ""):gsub("\\", "/"))
    end
    local function ReadVector(Value)
        if type(Value) ~= "table" then
            return { X = 0, Y = 0, Z = 0 }
        end
        return {
            X = Number(Value.x or Value.X, 0),
            Y = Number(Value.y or Value.Y, 0),
            Z = Number(Value.z or Value.Z, 0),
        }
    end
    local function ReadRotator(Value)
        if type(Value) ~= "table" then
            return { Pitch = 0, Yaw = 0, Roll = 0 }
        end
        return {
            Pitch = Number(Value.pitch or Value.Pitch, 0),
            Yaw = Number(Value.yaw or Value.Yaw, 0),
            Roll = Number(Value.roll or Value.Roll, 0),
        }
    end
    local function SetObjectArray(Array, Objects)
        if #Array > 0 then Array:Empty() end
        for Index, Object in ipairs(Objects) do Array[Index] = Object end
    end
    local function AsObject(Value)
        if not Value then
            return nil
        end
        local Unwrapped, Inner = pcall(function()
            return Value:get()
        end)
        if Unwrapped and Inner and Inner ~= Value then
            local Valid, IsValid = pcall(function()
                return Inner:IsValid()
            end)
            if Valid and IsValid then
                return Inner
            end
        end
        local Valid, IsValid = pcall(function()
            return Value:IsValid()
        end)
        if Valid and IsValid then
            return Value
        end
        return nil
    end
    M.Util.Log = Log
    M.Util.LogDebug = LogDebug
    M.Util.LogWarn = LogWarn
    M.Util.LogError = LogError
    M.Util.AsString = AsString
    M.Util.Number = Number
    M.Util.CleanPath = CleanPath
    M.Util.ReadVector = ReadVector
    M.Util.ReadRotator = ReadRotator
    M.Util.SetObjectArray = SetObjectArray
    M.Util.AsObject = AsObject
end


-- JSON 解析为 Lua 表
do
    local Json = M.Json
    local function JsonError(Text, Position, Message)
        error(string.format("JSON error at %d: %s near '%s'", Position, Message,
            Text:sub(Position, Position + 24)), 0)
    end
    local function SkipWhitespace(Text, Position)
        while true do
            local C = Text:sub(Position, Position)
            if C == " " or C == "\n" or C == "\r" or C == "\t" then
                Position = Position + 1
            else
                return Position
            end
        end
    end
    local function ParseString(Text, Position)
        local Out = {}
        Position = Position + 1
        while true do
            local C = Text:sub(Position, Position)
            if C == "" then
                JsonError(Text, Position, "unterminated string")
            elseif C == '"' then
                return table.concat(Out), Position + 1
            elseif C == "\\" then
                local Escape = Text:sub(Position + 1, Position + 1)
                if Escape == '"' or Escape == "\\" or Escape == "/" then
                    Out[#Out + 1] = Escape
                    Position = Position + 2
                elseif Escape == "b" then
                    Out[#Out + 1] = "\b"
                    Position = Position + 2
                elseif Escape == "f" then
                    Out[#Out + 1] = "\f"
                    Position = Position + 2
                elseif Escape == "n" then
                    Out[#Out + 1] = "\n"
                    Position = Position + 2
                elseif Escape == "r" then
                    Out[#Out + 1] = "\r"
                    Position = Position + 2
                elseif Escape == "t" then
                    Out[#Out + 1] = "\t"
                    Position = Position + 2
                elseif Escape == "u" then
                    local Hex = Text:sub(Position + 2, Position + 5)
                    local Codepoint = tonumber(Hex, 16)
                    if not Codepoint then
                        JsonError(Text, Position, "bad unicode escape")
                    end
                    Position = Position + 6
                    if Codepoint >= 0xD800 and Codepoint <= 0xDBFF then
                        local NextIsLow = Text:sub(Position, Position) == "\\" and
                            Text:sub(Position + 1, Position + 1) == "u"
                        if NextIsLow then
                            local Low = tonumber(Text:sub(Position + 2, Position + 5), 16)
                            if Low and Low >= 0xDC00 and Low <= 0xDFFF then
                                Codepoint = 0x10000 + (Codepoint - 0xD800) * 0x400 + (Low - 0xDC00)
                                Position = Position + 6
                            end
                        end
                    end
                    if Codepoint >= 0xD800 and Codepoint <= 0xDFFF then
                        Codepoint = 0xFFFD
                    end
                    Out[#Out + 1] = utf8.char(Codepoint)
                else
                    JsonError(Text, Position, "bad escape")
                end
            else
                Out[#Out + 1] = C
                Position = Position + 1
            end
        end
    end
    local function ParseNumber(Text, Position)
        local Start = Position
        local C = Text:sub(Position, Position)
        if C == "-" then
            Position = Position + 1
        end
        local HasDigits = false
        while Text:sub(Position, Position):match("%d") do
            Position = Position + 1
            HasDigits = true
        end
        if Text:sub(Position, Position) == "." then
            Position = Position + 1
            while Text:sub(Position, Position):match("%d") do
                Position = Position + 1
            end
        end
        if Text:sub(Position, Position):match("[eE]") then
            Position = Position + 1
            local Sign = Text:sub(Position, Position)
            if Sign == "+" or Sign == "-" then
                Position = Position + 1
            end
            while Text:sub(Position, Position):match("%d") do
                Position = Position + 1
            end
        end
        if not HasDigits then
            JsonError(Text, Position, "bad number")
        end
        local Value = tonumber(Text:sub(Start, Position - 1))
        if not Value then
            JsonError(Text, Start, "bad number")
        end
        return Value, Position
    end
    local ParseValue
    local function ParseArray(Text, Position)
        local Out = {}
        Position = SkipWhitespace(Text, Position + 1)
        if Text:sub(Position, Position) == "]" then
            return Out, Position + 1
        end
        while true do
            local Value
            Value, Position = ParseValue(Text, Position)
            Out[#Out + 1] = Value
            Position = SkipWhitespace(Text, Position)
            local C = Text:sub(Position, Position)
            if C == "," then
                Position = Position + 1
            elseif C == "]" then
                return Out, Position + 1
            else
                JsonError(Text, Position, "expected ',' or ']'")
            end
        end
    end
    local function ParseObject(Text, Position)
        local Out = {}
        Position = SkipWhitespace(Text, Position + 1)
        if Text:sub(Position, Position) == "}" then
            return Out, Position + 1
        end
        while true do
            local Key
            Key, Position = ParseString(Text, Position)
            Position = SkipWhitespace(Text, Position)
            if Text:sub(Position, Position) ~= ":" then
                JsonError(Text, Position, "expected ':'")
            end
            Position = Position + 1
            local Value
            Value, Position = ParseValue(Text, Position)
            Out[Key] = Value
            Position = SkipWhitespace(Text, Position)
            local C = Text:sub(Position, Position)
            if C == "," then
                Position = SkipWhitespace(Text, Position + 1)
            elseif C == "}" then
                return Out, Position + 1
            else
                JsonError(Text, Position, "expected ',' or '}'")
            end
        end
    end
    ParseValue = function(Text, Position)
        Position = SkipWhitespace(Text, Position)
        local C = Text:sub(Position, Position)
        if C == "{" then
            return ParseObject(Text, Position)
        elseif C == "[" then
            return ParseArray(Text, Position)
        elseif C == '"' then
            return ParseString(Text, Position)
        elseif Text:sub(Position, Position + 3) == "true" then
            return true, Position + 4
        elseif Text:sub(Position, Position + 4) == "false" then
            return false, Position + 5
        elseif Text:sub(Position, Position + 3) == "null" then
            return nil, Position + 4
        elseif C == "-" or C:match("%d") then
            return ParseNumber(Text, Position)
        end
        JsonError(Text, Position, "unexpected character")
    end
    function Json.decode(Text)
        local Position = SkipWhitespace(Text, 1)
        local Value
        Value, Position = ParseValue(Text, Position)
        Position = SkipWhitespace(Text, Position)
        if Position <= #Text then
            JsonError(Text, Position, "trailing data")
        end
        return Value
    end
end


-- 对象获取
do
    local UEHelpers = require("UEHelpers")
    local Util = M.Util
    local Log = Util.Log
    local LogDebug = Util.LogDebug
    local LogWarn = Util.LogWarn
    local LogError = Util.LogError
    local function GetWorld(Self)
        if Self then
            local SelfOk, SelfWorld = pcall(function()
                return Self:GetWorld()
            end)
            if SelfOk and SelfWorld and SelfWorld:IsValid() then
                return SelfWorld
            end
        end
        local Ok, World = pcall(function()
            return UEHelpers.GetWorld()
        end)
        if Ok and World and World:IsValid() then
            return World
        end
        return nil
    end
    local function IsMapUGC(World)
        if World == nil then
            return false
        end
        local ValidOk, Valid = pcall(function()
            return World:IsValid()
        end)
        if not ValidOk or not Valid then
            return false
        end
        local OkFull, FullName = pcall(function()
            return World:GetFullName()
        end)
        return OkFull and type(FullName) == "string" and FullName:find("Map_UGC", 1, true) ~= nil
    end
    local function FindPlayerStart(World)
        local Ok, Start = pcall(FindFirstOf, "PlayerStart")
        if not Ok or not Start or not Start:IsValid() then
            return nil
        end
        local StartWorld = Start:GetWorld()
        if StartWorld and StartWorld:IsValid() and StartWorld == World then
            return Start
        end
        return nil
    end
    local function GetPlayerControllerForWorld(World)
        local PC = UEHelpers.GetGameplayStatics():GetPlayerController(World, 0)
        if PC and PC:IsValid() then
            return PC
        end
        return nil
    end
    local function SetPlayerToLocationRotation(World, Location, Rotation, LogMessage)
        local PC = GetPlayerControllerForWorld(World)
        if not PC or not PC:IsValid() then
            LogWarn("Cant move player: PlayerController is not valid")
            return false
        end
        local Pawn = PC.Pawn
        if not Pawn or not Pawn:IsValid() then
            LogWarn("Cant move player: Pawn is not valid")
            return false
        end
        if not Pawn:K2_SetActorLocationAndRotation(Location, Rotation, false, {}, true) then
            LogWarn("Cant move player: teleport failed")
            return false
        end
        PC:SetControlRotation(Rotation)
        Log(LogMessage)
        return true
    end
    local function SetPlayerToPlayerStart(World, PlayerStart)
        return SetPlayerToLocationRotation(World, PlayerStart:K2_GetActorLocation(),
            PlayerStart:K2_GetActorRotation(), "Player moved to map PlayerStart")
    end
    local function PollOnGameThread(Check, Interval)
        Interval = Interval or 500
        local function Poll()
            ExecuteInGameThread(function()
                if not Check() then
                    ExecuteWithDelay(Interval, Poll)
                end
            end)
        end
        ExecuteWithDelay(Interval, Poll)
    end
    M.World.GetWorld = GetWorld
    M.World.IsMapUGC = IsMapUGC
    M.World.FindPlayerStart = FindPlayerStart
    M.World.GetPlayerControllerForWorld = GetPlayerControllerForWorld
    M.World.SetPlayerToLocationRotation = SetPlayerToLocationRotation
    M.World.SetPlayerToPlayerStart = SetPlayerToPlayerStart
    M.World.PollOnGameThread = PollOnGameThread
end


-- 读取文件夹中的 JSON 
do
    local Config = M.Config
    local Util = M.Util
    local Json = M.Json
    local Log = Util.Log
    local LogDebug = Util.LogDebug
    local LogWarn = Util.LogWarn
    local LogError = Util.LogError
    local CleanPath = Util.CleanPath
    local AsString = Util.AsString
    local Utf8FileBridge = nil
    local Utf8FileBridgeCounter = 0
    local function GetUtf8FileBridge()
        if Utf8FileBridge ~= nil then
            return Utf8FileBridge or nil
        end
        local Temp = os.getenv("TEMP") or os.getenv("TMP")
        if type(Temp) ~= "string" or Temp == "" then
            LogWarn("Unicode file bridge unavailable: TEMP is not set")
            Utf8FileBridge = false
            return nil
        end
        Temp = Temp:gsub("\\", "/"):gsub("/+$", "")
        if Temp:find("[\128-\255]") then
            LogWarn("Unicode file bridge unavailable: TEMP path is not ASCII")
            Utf8FileBridge = false
            return nil
        end
        local ScriptPath = Temp .. "/ue4ss-ugc-v4-file-bridge.ps1"
        local Script = table.concat({
            "param([ValidateSet('Read','List','Map')][string]$Action, [string]$InputFile, [string]$OutputFile)",
            "$ErrorActionPreference = 'Stop'",
            "try {",
            "    $InputPath = [IO.File]::ReadAllText($InputFile, [Text.Encoding]::UTF8).Trim()",
            "    if ($Action -eq 'Read') {",
            "        [IO.File]::WriteAllBytes($OutputFile, [IO.File]::ReadAllBytes($InputPath))",
            "    } elseif ($Action -eq 'Map') {",
            "        $Fso = New-Object -ComObject Scripting.FileSystemObject",
            "        [string[]]$Names = @([IO.Directory]::GetFiles($InputPath) | Where-Object {",
            "            [IO.Path]::GetExtension($_).Equals('.json', [StringComparison]::OrdinalIgnoreCase)",
            "        } | ForEach-Object {",
            "            $Short = $Fso.GetFile($_).ShortPath",
            "            if ($Short) { '{0}|{1}' -f $Short, [IO.Path]::GetFileName($_) }",
            "        })",
            "        [IO.File]::WriteAllLines($OutputFile, $Names, [Text.UTF8Encoding]::new($false))",
            "    } else {",
            "        [string[]]$Names = @([IO.Directory]::GetFiles($InputPath) | Where-Object {",
            "            [IO.Path]::GetExtension($_).Equals('.json', [StringComparison]::OrdinalIgnoreCase)",
            "        } | ForEach-Object { [IO.Path]::GetFileName($_) })",
            "        [IO.File]::WriteAllLines($OutputFile, $Names, [Text.UTF8Encoding]::new($false))",
            "    }",
            "    exit 0",
            "} catch {",
            "    [Console]::Error.WriteLine($_.Exception.Message)",
            "    exit 2",
            "}",
        }, "\r\n")
        local File, OpenError = io.open(ScriptPath, "wb")
        if not File then
            LogWarn("Unicode file bridge unavailable: " .. tostring(OpenError))
            Utf8FileBridge = false
            return nil
        end
        local WriteOk, WriteError = pcall(function() File:write(Script) end)
        File:close()
        if not WriteOk then
            LogWarn("Unicode file bridge write failed: " .. tostring(WriteError))
            Utf8FileBridge = false
            return nil
        end
        Utf8FileBridge = { Temp = Temp, Script = ScriptPath }
        LogDebug("Enabled Unicode file bridge for exported scene JSON files")
        return Utf8FileBridge
    end
    local function InvokeUtf8FileBridge(Action, InputPath)
        local Bridge = GetUtf8FileBridge()
        if not Bridge then
            return nil, "Unicode file bridge is unavailable"
        end
        Utf8FileBridgeCounter = Utf8FileBridgeCounter + 1
        local Token = string.format("%d-%d-%s", os.time(), Utf8FileBridgeCounter,
            tostring({}):match("(%x+)$") or "0")
        local RequestPath = Bridge.Temp .. "/ue4ss-ugc-" .. Token .. ".in"
        local OutputPath = Bridge.Temp .. "/ue4ss-ugc-" .. Token .. ".out"
        local Request, OpenError = io.open(RequestPath, "wb")
        if not Request then
            return nil, OpenError or ("cannot create " .. RequestPath)
        end
        Request:write(InputPath)
        Request:close()
        local Command = string.format(
            'powershell.exe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%s" -Action %s -InputFile "%s" -OutputFile "%s"',
            Bridge.Script, Action, RequestPath, OutputPath)
        local SpawnOk, Pipe = pcall(io.popen, Command, "r")
        if not SpawnOk or not Pipe then
            os.remove(RequestPath)
            return nil, "could not start PowerShell file bridge: " .. tostring(Pipe)
        end
        local Output = Pipe:read("*a") or ""
        local CloseOk, How, Code = Pipe:close()
        os.remove(RequestPath)
        if not CloseOk or How ~= "exit" or tonumber(Code) ~= 0 then
            os.remove(OutputPath)
            return nil, string.format("PowerShell file bridge failed (%s %s): %s",
                tostring(How), tostring(Code), Output)
        end
        return OutputPath
    end
    local ShortPathCache = {}
    local ShortPathLogged = false
    local function LoadShortJsonPaths(Directory)
        if type(Directory) ~= "string" or Directory == "" or Directory:find("[\128-\255]") then
            return nil
        end
        local OutputPath = InvokeUtf8FileBridge("Map", Directory)
        if not OutputPath then
            return nil
        end
        local File = io.open(OutputPath, "rb")
        if not File then
            os.remove(OutputPath)
            return nil
        end
        local Text = File:read("*a")
        File:close()
        os.remove(OutputPath)
        local Paths = {}
        local SawLine, Skipped = false, false
        for Line in Text:gmatch("[^\r\n]+") do
            local ShortPath, LongName = Line:match("^(.-)|(.+)$")
            if ShortPath and LongName then
                SawLine = true
                if ShortPath:find("[\128-\255]") then
                    Skipped = true
                else
                    Paths[LongName:lower()] = { Path = ShortPath, Name = LongName }
                end
            end
        end
        if Skipped or (SawLine and next(Paths) == nil) then
            return nil
        end
        return Paths
    end
    local function GetShortJsonPath(Path)
        local Directory, Name = Path:match("^(.*)/([^/]+)$")
        if not Directory or not Name then
            return nil
        end
        local CacheKey = Directory:lower()
        local LowerName = Name:lower()
        local Cached = ShortPathCache[CacheKey]
        if Cached and Cached[LowerName] then
            return Cached[LowerName].Path
        end
        local Paths = LoadShortJsonPaths(Directory)
        if not Paths then
            return nil
        end
        ShortPathCache[CacheKey] = Paths
        return Paths[LowerName] and Paths[LowerName].Path or nil
    end
    local function ReadJsonFile(Path)
        Path = CleanPath(Path)
        Path = Path:gsub("\\", "/")
        local File, OpenError = io.open(Path, "rb")
        local Text
        if File then
            Text = File:read("*a")
            File:close()
        else
            local ShortPath = GetShortJsonPath(Path)
            local ShortFile = ShortPath and io.open(ShortPath, "rb") or nil
            if ShortFile then
                Text = ShortFile:read("*a")
                ShortFile:close()
                if not ShortPathLogged then
                    ShortPathLogged = true
                    LogDebug("Using ASCII short paths for Unicode scene JSON files")
                end
            end
        end
        if not Text then
            local BridgePath, BridgeError = InvokeUtf8FileBridge("Read", Path)
            if not BridgePath then
                return nil, OpenError or BridgeError or ("cannot open " .. Path)
            end
            local BridgeFile, BridgeOpenError = io.open(BridgePath, "rb")
            if not BridgeFile then
                os.remove(BridgePath)
                return nil, BridgeOpenError or ("cannot open " .. Path)
            end
            Text = BridgeFile:read("*a")
            BridgeFile:close()
            os.remove(BridgePath)
        end
        Text = Text:gsub("^\239\187\191", "")
        local Ok, Data = pcall(Json.decode, Text)
        if not Ok then
            return nil, Data
        end
        return Data
    end
    local function GetJsonFolderPath()
        local Ok, Dirs = pcall(IterateGameDirectories)
        if Ok and Dirs and Dirs.Game and Dirs.Game.Content and Dirs.Game.Content.Paks then
            local Directory = Dirs.Game.Content.Paks.GhostrunnerUGC
            if Directory and Directory.__absolute_path then
                return CleanPath(Directory.__absolute_path)
            end
        end
        return Config.FALLBACK_JSON_FOLDER
    end
    local function ResolveAgainstJsonFolder(Path)
        Path = CleanPath(Path)
        if not Path or Path == "" or Path == "nil" then
            return nil
        end
        local First = Path:sub(1, 1)
        local IsAbsolute = First == "/" or First == "\\" or Path:match("^%a:") ~= nil
        if IsAbsolute then
            return Path
        end
        local Folder = GetJsonFolderPath()
        if Folder and Folder ~= "" then
            Folder = Folder:gsub("/+$", "")
            return Folder .. "/" .. Path
        end
        return Path
    end
    local function ResolveJsonPath(Self, JsonPath)
        local FromParam = ResolveAgainstJsonFolder(AsString(JsonPath))
        if FromParam then
            return FromParam
        end
        if Self then
            local FromVariable = ResolveAgainstJsonFolder(AsString(Self.SceneJsonPath))
            if FromVariable then
                return FromVariable
            end
        end
        return Config.DEFAULT_JSON_PATH
    end
    local function CollectJsonFiles(Directory, OutFiles)
        if type(Directory) ~= "table" then
            return
        end
        for _, File in pairs(Directory.__files or {}) do
            local Name = nil
            if type(File) == "table" then
                Name = File.__name or File.__absolute_path
            elseif type(File) == "string" then
                Name = File
            end
            if Name and Name:lower():match("%.json$") then
                table.insert(OutFiles, Name)
            end
        end
        for Key, SubDirectory in pairs(Directory) do
            if type(Key) == "string" and Key:sub(1, 2) ~= "__"
                and type(SubDirectory) == "table" and SubDirectory.__files then
                CollectJsonFiles(SubDirectory, OutFiles)
            end
        end
    end
    local function CollectJsonFilesFromPath(Path, OutFiles)
        Path = CleanPath(Path)
        if not Path then
            return
        end
        local ShortPaths = LoadShortJsonPaths(Path)
        if ShortPaths then
            for _, Entry in pairs(ShortPaths) do
                table.insert(OutFiles, Entry.Name)
            end
            return
        end
        local OutputPath, BridgeError = InvokeUtf8FileBridge("List", Path)
        if not OutputPath then
            LogWarn("Could not list JSON files: " .. tostring(BridgeError))
            return
        end
        local File, OpenError = io.open(OutputPath, "rb")
        if not File then
            os.remove(OutputPath)
            LogWarn("Could not read JSON file list: " .. tostring(OpenError))
            return
        end
        local Text = File:read("*a")
        File:close()
        os.remove(OutputPath)
        Text = Text:gsub("^\239\187\191", "")
        for Line in Text:gmatch("[^\r\n]+") do
            local CleanLine = Line:gsub("\r", "")
            if CleanLine:lower():match("%.json$") then
                table.insert(OutFiles, CleanLine)
            end
        end
    end
    local function GetJsonDirectory()
        local Ok, Dirs = pcall(IterateGameDirectories)
        if not Ok or not Dirs or not Dirs.Game or not Dirs.Game.Content then
            return nil
        end
        local Paks = Dirs.Game.Content.Paks
        if not Paks then
            return nil
        end
        local Directory = Paks.GhostrunnerUGC
        if not Directory then
            local RefreshOk, Refreshed = pcall(IterateGameDirectories)
            if RefreshOk and Refreshed and Refreshed.Game and Refreshed.Game.Content
                and Refreshed.Game.Content.Paks then
                Directory = Refreshed.Game.Content.Paks.GhostrunnerUGC
            end
        end
        return Directory
    end
    local function PreloadShortPaths()
        local InitialJsonFolder = CleanPath(GetJsonFolderPath())
        local InitialShortPaths = InitialJsonFolder and LoadShortJsonPaths(InitialJsonFolder) or nil
        if InitialShortPaths then
            ShortPathCache[InitialJsonFolder:lower()] = InitialShortPaths
            LogDebug("Prepared ASCII short paths for exported scene JSON files")
        end
    end
    M.JsonFiles.GetJsonFolderPath = GetJsonFolderPath
    M.JsonFiles.ResolveAgainstJsonFolder = ResolveAgainstJsonFolder
    M.JsonFiles.ResolveJsonPath = ResolveJsonPath
    M.JsonFiles.GetJsonDirectory = GetJsonDirectory
    M.JsonFiles.CollectJsonFiles = CollectJsonFiles
    M.JsonFiles.CollectJsonFilesFromPath = CollectJsonFilesFromPath
    M.JsonFiles.LoadShortJsonPaths = LoadShortJsonPaths
    M.JsonFiles.ReadJsonFile = ReadJsonFile
    M.JsonFiles.PreloadShortPaths = PreloadShortPaths
end


-- 查询ModActor
do
    local UEHelpers = require("UEHelpers")
    local Config = M.Config
    local Runtime = M.Runtime
    local Util = M.Util
    local WorldAPI = M.World
    local Log = Util.Log
    local LogDebug = Util.LogDebug
    local LogWarn = Util.LogWarn
    local LogError = Util.LogError
    local ActorRegistry = M.ActorRegistry
    function ActorRegistry.GetCurrent()
        return Runtime.ModActor
    end
    function ActorRegistry.SetCurrent(Actor)
        Runtime.ModActor = Actor
    end
    function ActorRegistry.GetForWorld(World)
        local WorldAddress = World:GetAddress()
        local Current = Runtime.ModActor
        if Current and Current:IsValid() then
            local ActorWorld = Current:GetWorld()
            if ActorWorld and ActorWorld:IsValid() and ActorWorld:GetAddress() == WorldAddress then
                return Current
            end
        end
        for _, Candidate in ipairs(FindAllOf("Actor") or {}) do
            if Candidate:IsValid() and Candidate:GetClass():GetFullName():find(Config.MOD_ACTOR_CLASS, 1, true) then
                local ActorWorld = Candidate:GetWorld()
                if ActorWorld and ActorWorld:IsValid() and ActorWorld:GetAddress() == WorldAddress then
                    Runtime.ModActor = Candidate
                    LogDebug("Resolved ModActor in the import world for Blueprint spawning")
                    return Candidate
                end
            end
        end
        return nil
    end
    function ActorRegistry.EffectiveSelf(Self)
        if type(Self) == "userdata" and tostring(Self):match("^RemoteUnrealParam:") then
            local UnwrapOk, Inner = pcall(function() return Self:get() end)
            if UnwrapOk and Inner ~= nil then
                Self = Inner
            end
        end
        local SelfValid = false
        if Self then
            local ValidOk, Valid = pcall(function() return Self:IsValid() end)
            SelfValid = ValidOk and Valid == true
        end
        if not SelfValid then
            local World = WorldAPI.GetWorld(UEHelpers.GetGameInstance())
            local Current = World and ActorRegistry.GetForWorld(World)
            return Current or Runtime.ModActor
        end
        local Ok, FullName = pcall(function()
            return Self:GetFullName()
        end)
        if Ok and type(FullName) == "string" and FullName:find("Default__", 1, true)
            and Runtime.ModActor and Runtime.ModActor:IsValid() then
            return Runtime.ModActor
        end
        return Self
    end
end


-- 加载基础资产
do
    local UEHelpers = require("UEHelpers")
    local Util = M.Util
    local ActorRegistry = M.ActorRegistry
    local Log = Util.Log
    local LogDebug = Util.LogDebug
    local LogWarn = Util.LogWarn
    local LogError = Util.LogError
    local ReadRotator = Util.ReadRotator
    local GetModActorForWorld = ActorRegistry.GetForWorld
    local ObjectCache = {}
    local function NormalizeAssetPath(Path)
        if type(Path) ~= "string" or Path == "" then
            return nil
        end
        Path = Path:gsub("\\", "/")
        if Path:sub(1, 1) ~= "/" then
            Path = "/" .. Path
        end
        Path = Path:gsub("%.uasset$", "")
        if not Path:find("%.") then
            local Leaf = Path:match("([^/]+)$") or Path
            Path = Path .. "." .. Leaf
        end
        return Path
    end
    local function PackagePath(ObjectPath)
        return ObjectPath:match("^(.*)%.[^./]+$") or ObjectPath
    end
    local function FindOrLoadObject(Path)
        Path = NormalizeAssetPath(Path)
        if not Path then
            return nil
        end
        local Cached = ObjectCache[Path]
        if Cached then
            local CacheOk, CacheValid = pcall(function()
                return Cached:IsValid()
            end)
            if CacheOk and CacheValid then
                return Cached
            end
            ObjectCache[Path] = nil
        end
        local function Find()
            local Ok, Object = pcall(StaticFindObject, Path)
            if Ok and Object and Object:IsValid() then
                return Object
            end
            return nil
        end
        local Package = PackagePath(Path)
        LogDebug("Loading package: " .. Package)
        local FullOk, FullObject = pcall(LoadAsset, Path)
        if FullOk and FullObject and FullObject:IsValid() then
            ObjectCache[Path] = FullObject
            return FullObject
        end
        if Path:sub(-2) == "_C" then
            local Ok, Class = pcall(function()
                local Helpers = StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers")
                if Helpers and Helpers:IsValid() then
                    return Helpers:GetAsset({ ObjectPath = UEHelpers.FindOrAddFName(Path) })
                end
            end)
            if Ok and Class and Class:IsValid() then
                ObjectCache[Path] = Class
                return Class
            end
        end
        local PackageOk, PackageObject = pcall(LoadAsset, Package)
        if PackageOk and PackageObject and PackageObject:IsValid() then
            ObjectCache[Path] = PackageObject
            return PackageObject
        end
        local Object = Find()
        if Object then
            ObjectCache[Path] = Object
        end
        return Object
    end
    local function SpawnAt(World, Class, Location, Rotation)
        local Ok, Actor = pcall(function()
            return World:SpawnActor(Class, Location, Rotation)
        end)
        if Ok and Actor and Actor:IsValid() then
            return Actor
        end
        return nil
    end
    local function ApplyScale(Actor, Scale)
        pcall(function()
            Actor:SetActorScale3D(Scale)
        end)
    end
    local function SpawnImportedNativeActor(World, Class, Transform)
        local Bridge = GetModActorForWorld(World)
        local SpawnFunction = Bridge and Bridge.SpawnEnemyActor
        if SpawnFunction and SpawnFunction:IsValid() then
            local Ok, Actor = pcall(function()
                return Bridge:SpawnEnemyActor(Class, Transform.Location, Transform.Rotation, { X = 1, Y = 1, Z = 1 })
            end)
            if Ok and Actor and Actor:IsValid() then
                return Actor
            end
            LogWarn("Could not spawn native scene actor through ModActor: " .. tostring(Actor))
            return nil
        end
        local Actor = SpawnAt(World, Class, Transform.Location, ReadRotator())
        if not Actor then return nil end
        local Ok, Result = pcall(function()
            local Root = Actor.RootComponent
            if not Root or not Root:IsValid() then return true end
            Root:SetMobility(2)
            return Actor:K2_SetActorRotation(Transform.Rotation, true)
        end)
        if not Ok or not Result then
            LogWarn("Could not restore native scene actor rotation: " .. tostring(Result))
        end
        return Actor
    end
    local function GetBackfaceAssets()
        local RegistryHelpers = StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers")
        local function LoadBackfaceAsset(Path)
            local Asset = FindOrLoadObject(Path)
            if Asset then return Asset end
            local Ok, Found = pcall(function()
                return RegistryHelpers:GetAsset({ ObjectPath = UEHelpers.FindOrAddFName(Path) })
            end)
            if Ok and Found and Found:IsValid() then return Found end
        end
        local MeshActorClass = LoadBackfaceAsset("/Game/Mods/GhostrunnerUGC/BP_UGCStaticMesh.BP_UGCStaticMesh_C")
        local SkipMaterial = LoadBackfaceAsset("/Game/Mods/GhostrunnerUGC/M_UGCBackfaceSkip.M_UGCBackfaceSkip")
        if not MeshActorClass or not SkipMaterial then
            LogWarn("UGC backface rendering requires BP_UGCStaticMesh and M_UGCBackfaceSkip in the mod pak")
            return nil
        end
        local MaterialClass = StaticFindObject("/Script/Engine.Material")
        local DynamicClass = StaticFindObject("/Script/Engine.MaterialInstanceDynamic")
        local TwoSided = {}
        local function IsTwoSided(Material)
            local Instance = Material
            while Instance and Instance:IsValid() do
                if Instance:IsA(MaterialClass) then return Instance.TwoSided == true end
                local Overrides = Instance.BasePropertyOverrides
                if Overrides and Overrides.bOverride_TwoSided and not Instance:IsA(DynamicClass) then
                    return Overrides.TwoSided == true
                end
                Instance = Instance.Parent
            end
            return false
        end
        return MeshActorClass, function(Mesh)
            local Overrides = {}
            local NeedsBackfaces = false
            for Slot = 0, #Mesh.StaticMaterials - 1 do
                local Material = Mesh:GetMaterial(Slot)
                local DrawsBothSides = false
                if Material and Material:IsValid() then
                    local Key = Material:GetAddress()
                    if TwoSided[Key] == nil then TwoSided[Key] = IsTwoSided(Material) end
                    DrawsBothSides = TwoSided[Key]
                end
                if DrawsBothSides then
                    Overrides[Slot] = SkipMaterial
                else
                    NeedsBackfaces = true
                end
            end
            if NeedsBackfaces then return Overrides end
        end
    end
    local function SetBackfaceMesh(Actor, Source, Mesh, BackfaceMaterials)
        local Ok, Error = pcall(function()
            local Back = Actor.UGCBackfaceMesh
            assert(Back and Back:IsValid(), "missing backface mesh component")
            Back:SetReverseCulling(not Source.bReverseCulling)
            Back:SetReceivesDecals(Source.bReceivesDecals)
            assert(Back:SetStaticMesh(Mesh), "could not set the backface mesh")
            for Slot = 0, Source:GetNumMaterials() - 1 do
                local Material = BackfaceMaterials[Slot] or Source:GetMaterial(Slot)
                if Material and Material:IsValid() then Back:SetMaterial(Slot, Material) end
            end
            Back:SetVisibility(true, false)
        end)
        if not Ok then
            LogWarn("Could not add UGC backfaces for " .. Actor:GetFullName() .. ": " .. tostring(Error))
        end
    end
    local function SpawnStaticMesh(World, Class, Mesh, Transform, BackfaceMaterials)
        local Actor = SpawnImportedNativeActor(World, Class, Transform)
        if not Actor then
            return nil
        end
        local Component = Actor.StaticMeshComponent
        if Component and Component:IsValid() then
            pcall(function()
                Component:SetMobility(2)
            end)
            local Ok = pcall(function()
                Component:SetStaticMesh(Mesh)
            end)
            if not Ok then
                pcall(function()
                    Component.StaticMesh = Mesh
                end)
            end
        end
        ApplyScale(Actor, Transform.Scale)
        if BackfaceMaterials and Component and Component:IsValid() then
            SetBackfaceMesh(Actor, Component, Mesh, BackfaceMaterials)
        end
        return Actor
    end
    local function SpawnSkeletalMesh(World, Class, Mesh, Transform)
        local Actor = SpawnImportedNativeActor(World, Class, Transform)
        if not Actor then
            return nil
        end
        local Component = Actor.SkeletalMeshComponent
        if Component and Component:IsValid() then
            pcall(function()
                Component:SetMobility(2)
            end)
            local Ok = pcall(function()
                Component:SetSkeletalMesh(Mesh)
            end)
            if not Ok then
                pcall(function()
                    Component.SkeletalMesh = Mesh
                end)
            end
        end
        ApplyScale(Actor, Transform.Scale)
        return Actor
    end
    local function ResetObjectCache()
        ObjectCache = {}
    end
    M.Assets.FindOrLoadObject = FindOrLoadObject
    M.Assets.ResetObjectCache = ResetObjectCache
    M.Assets.SpawnAt = SpawnAt
    M.Assets.ApplyScale = ApplyScale
    M.Assets.SpawnImportedNativeActor = SpawnImportedNativeActor
    M.Assets.GetBackfaceAssets = GetBackfaceAssets
    M.Assets.SpawnStaticMesh = SpawnStaticMesh
    M.Assets.SpawnSkeletalMesh = SpawnSkeletalMesh
end


-- 根据已生成 Actor 计算场景包围盒，调整运行时 NavMesh 边界，并构建 SPIDERMAN 所需的网格和导航图
do
    local UEHelpers = require("UEHelpers")
    local Util = M.Util
    local AssetsAPI = M.Assets
    local ActorRegistry = M.ActorRegistry
    local Log = Util.Log
    local LogDebug = Util.LogDebug
    local LogWarn = Util.LogWarn
    local LogError = Util.LogError
    local ReadVector = Util.ReadVector
    local ReadRotator = Util.ReadRotator
    local SpawnAt = AssetsAPI.SpawnAt
    local GetModActorForWorld = ActorRegistry.GetForWorld
    local function IncludeNavigationBounds(Bounds, Actor)
        local Origin, Extent = {}, {}
        local Ok = pcall(function() Actor:GetActorBounds(true, Origin, Extent, true) end)
        if not Ok then return end
        for _, Axis in ipairs({"X", "Y", "Z"}) do
            local O, E = Origin[Axis], Extent[Axis]
            if type(O) ~= "number" or type(E) ~= "number" or O ~= O or E ~= E
                or O <= -math.huge or O >= math.huge or E < 0 or E >= math.huge then
                return
            end
        end
        if Extent.X + Extent.Y + Extent.Z == 0 then return end
        for _, Axis in ipairs({"X", "Y", "Z"}) do
            local Low, High = Origin[Axis] - Extent[Axis], Origin[Axis] + Extent[Axis]
            Bounds.Min[Axis] = math.min(Bounds.Min[Axis] or Low, Low)
            Bounds.Max[Axis] = math.max(Bounds.Max[Axis] or High, High)
        end
    end
    local function UpdateImportedNavigation(World, Bounds)
        if not Bounds.Min.X then return end
        local Ok, Error = pcall(function()
            local Volume
            for _, Candidate in ipairs(FindAllOf("NavMeshBoundsVolume") or {}) do
                if Candidate:IsValid() and Candidate:GetFullName():match("%.UGC_NavigationBounds$") then
                    local CandidateWorld = Candidate:GetWorld()
                    if CandidateWorld and CandidateWorld:IsValid() and CandidateWorld:GetAddress() == World:GetAddress() then
                        Volume = Candidate
                        break
                    end
                end
            end
            if not Volume then
                error("UGC_NavigationBounds is missing; update GhostrunnerUGC.pak")
            end
            local Library = StaticFindObject("/Script/NavigationSystem.Default__NavigationSystemV1")
            local Navigation = Library and Library:IsValid() and Library:GetNavigationSystem(World)
            if not Navigation or not Navigation:IsValid() then error("navigation system is unavailable") end
            local Center, Scale = {}, {}
            for _, Axis in ipairs({"X", "Y", "Z"}) do
                Center[Axis] = (Bounds.Min[Axis] + Bounds.Max[Axis]) / 2
                Scale[Axis] = (Bounds.Max[Axis] - Bounds.Min[Axis] + 1000) / 1000
            end
            Volume.RootComponent:SetMobility(2)
            Volume:SetActorScale3D(Scale)
            if not Volume:K2_SetActorLocation(Center, false, {}, true) then error("could not position navigation bounds") end
            Navigation:OnNavigationBoundsUpdated(Volume)
            LogDebug(string.format("Updated runtime navigation bounds: center=(%.1f, %.1f, %.1f) size=(%.1f, %.1f, %.1f)",
                Center.X, Center.Y, Center.Z, Scale.X * 1000, Scale.Y * 1000, Scale.Z * 1000))
        end)
        if not Ok then LogWarn("Could not update imported navigation: " .. tostring(Error)) end
    end
    local function AttachImportedSpiderExplosion(Spider)
        local Ok, Error = pcall(function()
            local Bomb = Spider.TickingBombComponent
            if not Bomb or not Bomb:IsValid() then return end
            local Collider = Bomb.ExplosionCollider
            local Root = Spider.RootComponent
            if not Collider or not Collider:IsValid() or not Root or not Root:IsValid() then return end
            local Parent = Collider:GetAttachParent()
            if not Parent or not Parent:IsValid() then
                if not Collider:K2_AttachToComponent(Root, UEHelpers.FindOrAddFName("None"), 2, 2, 2, false) then
                    error("could not attach the explosion collider to the spider")
                end
            end
        end)
        if not Ok then LogWarn("Could not initialize imported spider explosion: " .. tostring(Error)) end
    end
    local ImportedSpiderGrid, ImportedSpiderNavigation
    local function InitializeImportedSpiders(World, Spiders, Bounds)
        if #Spiders == 0 then return end
        for _, Spider in ipairs(Spiders) do
            AttachImportedSpiderExplosion(Spider)
        end
        local Ok, Error = pcall(function()
            if not Bounds.Min.X then error("spider navigation requires scene collision bounds") end
            local Center, Extent, Size = {}, {}, {}
            for _, Axis in ipairs({"X", "Y", "Z"}) do
                Center[Axis] = (Bounds.Min[Axis] + Bounds.Max[Axis]) / 2
                Extent[Axis] = (Bounds.Max[Axis] - Bounds.Min[Axis]) / 2 + 200
                Size[Axis] = Extent[Axis] * 2
            end
            local function InWorld(Actor)
                if not Actor or not Actor:IsValid() then return false end
                local ActorWorld = Actor:GetWorld()
                return ActorWorld and ActorWorld:IsValid() and ActorWorld:GetAddress() == World:GetAddress()
            end
            if not InWorld(ImportedSpiderGrid) then
                local Class = StaticFindObject("/Script/SpiderNavigation.SpiderNavGridBuilder")
                if not Class or not Class:IsValid() then error("spider grid builder class is unavailable") end
                local Bridge = GetModActorForWorld(World)
                if not Bridge then error("ModActor is unavailable for spider grid spawning") end
                LogDebug("Creating native spider navigation builder through Spawn Actor")
                local Scale = { X = 1, Y = 1, Z = 1 }
                local Builder = Bridge:BeginSpawnSceneActor(Class, Center, ReadRotator(), Scale)
                if not Builder or not Builder:IsValid() then error("could not begin spider grid spawning") end
                for Property, Name in pairs({ TracerActorBP = "SpiderNavGridTracer", NavPointActorBP = "SpiderNavPoint", NavPointEdgeActorBP = "SpiderNavPointEdge" }) do
                    local HelperClass = StaticFindObject("/Script/SpiderNavigation." .. Name)
                    if not HelperClass or not HelperClass:IsValid() then error("spider helper class is unavailable: " .. Name) end
                    Builder[Property] = HelperClass
                end
                Builder.bAutoSaveGrid = false
                Builder.bAutoRemoveTracers = true
                ImportedSpiderGrid = Bridge:FinishSpawnSceneActor(Builder, Center, ReadRotator(), Scale)
            end
            local Builder = ImportedSpiderGrid
            if not InWorld(Builder) then error("could not create the spider grid builder") end
            Builder:SetActorTickEnabled(false)
            Builder:SetActorScale3D({ X = 1, Y = 1, Z = 1 })
            Builder.bAutoSaveGrid = false
            Builder.bAutoRemoveTracers = true
            Builder:K2_SetActorLocation(Center, false, {}, true)
            Builder.VolumeBox:SetBoxExtent(Extent, false)
            Builder.VolumeBox:SetCollisionEnabled(0)
            local Step = math.max(200, (Size.X * Size.Y * Size.Z / 4096) ^ (1 / 3))
            while (math.ceil(Size.X / Step) + 1) * (math.ceil(Size.Y / Step) + 1) * (math.ceil(Size.Z / Step) + 1) > 8192 do
                Step = Step * 1.1
            end
            Builder.GridStepSize = Step
            local HelperTypes = { "SpiderNavPoint", "SpiderNavPointEdge", "SpiderNavGridTracer" }
            local ExistingHelpers = {}
            for _, Type in ipairs(HelperTypes) do
                for _, Helper in ipairs(FindAllOf(Type) or {}) do
                    if InWorld(Helper) then ExistingHelpers[Helper:GetAddress()] = true end
                end
            end
            LogDebug(string.format("Building native spider surface grid, step=%.1f", Step))
            local Points = Builder:BuildGrid()
            LogDebug("Native spider grid surface points=" .. tostring(Points))
            if Points <= 0 then error("no spider navigation surface points were generated") end
            if not InWorld(ImportedSpiderNavigation) then
                local Class = StaticFindObject("/Script/Ghostrunner.PenaltySpiderNavigation")
                if not Class or not Class:IsValid() then error("spider navigation class is unavailable") end
                ImportedSpiderNavigation = SpawnAt(World, Class, ReadVector(), ReadRotator())
            end
            local Navigation = ImportedSpiderNavigation
            if not InWorld(Navigation) then error("could not create spider navigation") end
            Navigation:EmptyGrid()
            Navigation:InitializeFromGridBuilder(Builder)
            local Nodes = Navigation:GetNavNodesCount()
            if Nodes <= 0 then error("spider navigation graph is empty") end
            for _, Type in ipairs(HelperTypes) do
                for _, Helper in ipairs(FindAllOf(Type) or {}) do
                    if InWorld(Helper) and not ExistingHelpers[Helper:GetAddress()] then
                        Helper:K2_DestroyActor()
                    end
                end
            end
            for _, Spider in ipairs(Spiders) do
                if InWorld(Spider) then
                    local Movement = Spider.SpiderMovement
                    if Movement and Movement:IsValid() then
                        Movement.SpiderNavGridBuilder = Builder
                        Movement:Initialize(Navigation)
                        Spider.InitialMovementSpeed = Movement.MaxMovementSpeed
                        Movement:Enable()
                    end
                end
            end
            Log(string.format("Initialized native spider navigation: %d nodes for %d spiders, grid step=%.1f", Nodes, #Spiders, Step))
        end)
        if not Ok then LogWarn("Could not initialize imported spider navigation: " .. tostring(Error)) end
    end
    M.Navigation.IncludeBounds = IncludeNavigationBounds
    M.Navigation.Update = UpdateImportedNavigation
    M.Navigation.InitializeSpiders = InitializeImportedSpiders
end


-- 加载 JSON 中的资产，按资产类型生成，并且赋予其保存的变量
do
    local Config = M.Config
    local Util = M.Util
    local JsonFiles = M.JsonFiles
    local AssetsAPI = M.Assets
    local ActorRegistry = M.ActorRegistry
    local WorldAPI = M.World
    local Navigation = M.Navigation
    local Log = Util.Log
    local LogDebug = Util.LogDebug
    local LogWarn = Util.LogWarn
    local LogError = Util.LogError
    local AsString = Util.AsString
    local ReadVector = Util.ReadVector
    local ReadRotator = Util.ReadRotator
    local SetObjectArray = Util.SetObjectArray
    local GetWorld = WorldAPI.GetWorld
    local FindOrLoadObject = AssetsAPI.FindOrLoadObject
    local ApplyScale = AssetsAPI.ApplyScale
    local SpawnImportedNativeActor = AssetsAPI.SpawnImportedNativeActor
    local SpawnStaticMesh = AssetsAPI.SpawnStaticMesh
    local SpawnSkeletalMesh = AssetsAPI.SpawnSkeletalMesh
    local GetBackfaceAssets = AssetsAPI.GetBackfaceAssets
    local GetModActorForWorld = ActorRegistry.GetForWorld
    local ReadJsonFile = JsonFiles.ReadJsonFile
    local function RestoreLaserVisibility(Actor)
        local ActorOk, ActorError = pcall(function()
            Actor:SetActorHiddenInGame(false)
        end)
        local Root
        local RootOk, RootFound = pcall(function()
            Root = Actor.RootComponent
            if not Root or not Root:IsValid() then return false end
            local HiddenOk = pcall(function() Root:SetHiddenInGame(false, true) end)
            local VisibleOk = pcall(function() Root:SetVisibility(true, true) end)
            return HiddenOk and VisibleOk
        end)
        local ActorHidden, RootVisible = "unknown", "unknown"
        pcall(function() ActorHidden = tostring(Actor.bHidden) end)
        if Root and Root:IsValid() then
            pcall(function() RootVisible = tostring(Root.bVisible) end)
        end
        if not ActorOk or not RootOk or not RootFound then
            LogWarn("UGC Laser visibility restore incomplete: actor=" .. tostring(ActorError)
                .. " root=" .. tostring(RootFound))
        end
        LogDebug("UGC Laser visibility state: actorHidden=" .. ActorHidden .. " rootVisible=" .. RootVisible .. "")
    end
    local STRONG_FAN_CLASS = "BlueprintGeneratedClass /Game/Blueprints/LD_Blueprints/Strong_spinning_fan_up.Strong_spinning_fan_up_C"
    local function ApplyFanHeight(Actor, Height)
        local Trigger = Actor.trigger
        if not Trigger or not Trigger:IsValid() then
            error("Strong_spinning_fan_up.trigger is not ready")
        end
        local RelativeScale = Trigger.RelativeScale3D
        local ScaleX, ScaleY = RelativeScale.X, RelativeScale.Y
        Trigger:K2_SetRelativeLocationAndRotation(
            { X = 0, Y = 0, Z = Height / 2 },
            { Pitch = 0, Yaw = 0, Roll = 0 }, false, {}, true)
        Trigger:SetRelativeScale3D({ X = ScaleX, Y = ScaleY, Z = (Height + 60) / 100 })
    end
    local function InitializePistonTravel(Actor)
        local Point1, Point2 = Actor.Point1, Actor.Point2
        local Wall = Actor.SM_Crusher_Wall
        if not Point1 or not Point1:IsValid() or not Point2 or not Point2:IsValid()
            or not Wall or not Wall:IsValid() then
            error("Piston_Killing is missing its movement components")
        end
        local A, B = Point1.RelativeLocation, Point2.RelativeLocation
        if math.abs(A.X - B.X) + math.abs(A.Y - B.Y) + math.abs(A.Z - B.Z) > 0.01 then
            return
        end
        local Start = Wall.RelativeLocation
        Point1:K2_SetRelativeLocation({ X = Start.X, Y = Start.Y, Z = Start.Z }, false, {}, true)
        Point2:K2_SetRelativeLocation({ X = Start.X, Y = Start.Y + 1700, Z = Start.Z }, false, {}, true)
        LogDebug("Initialized Piston_Killing travel between Point1 and Point2")
    end
    local function RestoreFloatProperties(Actor, Properties, IsStrongFan, IsPiston)
        if type(Properties) ~= "table" then
            return
        end
        for Name, Value in pairs(Properties) do
            if IsStrongFan and Name == "FanHeight" then
            elseif type(Name) == "string" and type(Value) == "number" and Value == Value
                and Value > -math.huge and Value < math.huge then
                local Property = IsPiston and Name == "Delay Before Forward " and "Delay Before Forward" or Name
                if Property == Name or Properties[Property] == nil then
                    local Ok, Error = pcall(function()
                        if type(Actor[Property]) ~= "number" then
                            error("property is not numeric")
                        end
                        Actor[Property] = Value
                    end)
                    if not Ok then
                        LogWarn("Could not restore Blueprint float " .. Property .. ": " .. tostring(Error))
                    end
                end
            else
                LogWarn("Skipping invalid Blueprint float property: " .. tostring(Name))
            end
        end
    end
    local function ConfigureShurikenRiftDuration(Actor, Class, Properties)
        if Class:GetFullName() ~= "BlueprintGeneratedClass /Game/Blueprints/LD_Blueprints/Rifts/BP_RiftTrigger_Shuriken.BP_RiftTrigger_Shuriken_C"
            or Properties.CustomDuration ~= nil then
            return
        end
        local Duration = Properties.TimeToActivateRift
        if type(Duration) == "number" and Duration > 0 and Duration < math.huge then
            Actor.CustomDuration = Duration
            LogDebug("Applied Shuriken active duration=" .. Duration .. " from TimeToActivateRift")
        end
    end
    local BULLET_TIME_TRIGGER_CLASS = "BlueprintGeneratedClass /Game/Blueprints/LD_Blueprints/BP_RiftTriggerBulletTimeDevice.BP_RiftTriggerBulletTimeDevice_C"
    local BULLET_TIME_DEFAULT_CURVE = "/Game/Blueprints/FloatCurves/Player/FC_BulletTimeDevice5s.FC_BulletTimeDevice5s"
    local function ConfigureBulletTimeRiftDuration(Actor, Duration)
        local Source = Actor.TimeDilationCurve
        if not Source or not Source:IsValid() then
            Source = FindOrLoadObject(BULLET_TIME_DEFAULT_CURVE)
            assert(Source and Source:IsValid(), "the default Bullet Time curve is unavailable")
            Actor.TimeDilationCurve = Source
        end
        local MaxFloat = 3.4028234663852886e38
        if type(Duration) ~= "number" or not (Duration > 0 and Duration <= MaxFloat) then
            return
        end
        local OriginalKeys = Source.FloatCurve.Keys
        local EndTime = #OriginalKeys > 1 and OriginalKeys[#OriginalKeys].Time
        assert(EndTime and EndTime > 0 and EndTime <= MaxFloat, "invalid Bullet Time curve length")
        if Duration ~= EndTime then
            local Curve = StaticConstructObject(Source:GetClass(), Actor, 0, 0x40, 0, false, false, Source)
            assert(Curve and Curve:IsValid(), "could not copy the Bullet Time curve")
            local Keys = Curve.FloatCurve.Keys
            assert(#Keys == #OriginalKeys and Keys:GetArrayDataAddress() ~= OriginalKeys:GetArrayDataAddress(),
                "the Bullet Time curve copy does not own its keys")
            local TimeScale = Duration / EndTime
            for Index = 1, #Keys do
                local Key = Keys[Index]
                Key.Time = Key.Time * TimeScale
                Key.ArriveTangent = math.max(-MaxFloat, math.min(MaxFloat, Key.ArriveTangent / TimeScale))
                Key.LeaveTangent = math.max(-MaxFloat, math.min(MaxFloat, Key.LeaveTangent / TimeScale))
            end
            Actor.TimeDilationCurve = Curve
        end
        Actor.CustomDuration = Duration
        LogDebug("Applied Bullet Time duration=" .. Duration .. " from TimeToActivateRift")
    end
    local function RestoreTargetPointProperties(Bridge, Actor, Class, Transform, CreatedPoints)
        local Bindings = {
            ActualJumpPoints = "/Script/Ghostrunner.BossGhostrunnerCharacter",
            PhaseShiftPoints = "/Script/Ghostrunner.EnemyShooterPhaseShiftCharacter",
        }
        for Field, ClassPath in pairs(Bindings) do
            local Definitions = Transform[Field]
            local BaseClass = Definitions and StaticFindObject(ClassPath)
            if BaseClass and BaseClass:IsValid() and Class:IsChildOf(BaseClass) then
                local TargetPointClass = StaticFindObject("/Script/Engine.TargetPoint")
                if not TargetPointClass or not TargetPointClass:IsValid() then return end
                local function SpawnTargetPoint(Location, Rotation)
                    local Point = Bridge:SpawnEnemyActor(TargetPointClass, Location, Rotation, { X = 1, Y = 1, Z = 1 })
                    return Point and Point:IsValid() and Point or nil
                end
                local function IsFiniteTransformPart(Values)
                    for _, Value in pairs(Values) do
                        if Value ~= Value or math.abs(Value) > 3.402823466e38 then return false end
                    end
                    return true
                end
                for _, Saved in ipairs(Definitions) do
                    local SavedLocation = type(Saved) == "table" and (Saved.location or Saved.Location)
                    if type(SavedLocation) == "table" then
                        local Location = ReadVector(SavedLocation)
                        local Rotation = ReadRotator(Saved.rotation or Saved.Rotation)
                        if IsFiniteTransformPart(Location) and IsFiniteTransformPart(Rotation) then
                            local Point = SpawnTargetPoint(Location, Rotation)
                            if Point then CreatedPoints[#CreatedPoints + 1] = Point end
                        end
                    end
                end
                if Field == "PhaseShiftPoints" and #CreatedPoints == 1 then
                    local Home = SpawnTargetPoint(Transform.Location, Transform.Rotation)
                    if Home then table.insert(CreatedPoints, 1, Home) end
                end
                if #CreatedPoints > 0 then
                    SetObjectArray(Actor[Field], CreatedPoints)
                    if Field == "ActualJumpPoints" then
                        SetObjectArray(Actor.InitialJumpPoints, CreatedPoints)
                    end
                    LogDebug(string.format("Restored %d %s on %s", #CreatedPoints, Field, Actor:GetFullName()))
                else
                    LogWarn("No valid imported " .. Field .. " for " .. Actor:GetFullName())
                end
                return
            end
        end
    end
    local function SpawnClass(World, Class, Transform, IsBlueprint)
        local EnemyBaseClass = StaticFindObject("/Script/Ghostrunner.EnemyBaseCharacter")
        local BossBaseClass = StaticFindObject("/Script/Ghostrunner.BossBaseCharacter")
        local IsEnemy = EnemyBaseClass and EnemyBaseClass:IsValid() and Class:IsChildOf(EnemyBaseClass)
        local IsBoss = BossBaseClass and BossBaseClass:IsValid() and Class:IsChildOf(BossBaseClass)
        local Actor
        local CreatedTargetPoints
        local ClassName = Class:GetFullName()
        local IsBossTrigger = ClassName == Config.BOSS_TRIGGER_CLASS
        local IsLaser = ClassName:find("/Game/Blueprints/LD_Blueprints/Laser.Laser_C", 1, true) ~= nil
        local IsStrongFan = ClassName == STRONG_FAN_CLASS
        local IsBulletTime = ClassName == BULLET_TIME_TRIGGER_CLASS
        local IsPiston = ClassName == "BlueprintGeneratedClass /Game/Blueprints/LD_Blueprints/Piston_Killing.Piston_Killing_C"
        if IsEnemy or IsBlueprint or IsBossTrigger then
            local Ok, Result = pcall(function()
                local Bridge = GetModActorForWorld(World)
                if not Bridge then
                    error("ModActor is not ready in the import world")
                end
                local Properties = type(Transform.FloatProperties) == "table" and Transform.FloatProperties or {}
                if IsEnemy or IsBulletTime or IsBossTrigger or next(Properties) ~= nil then
                    Actor = Bridge:BeginSpawnSceneActor(Class, Transform.Location, Transform.Rotation, Transform.Scale)
                    if not Actor or not Actor:IsValid() then
                        error("BeginSpawnSceneActor did not return a valid actor")
                    end
                    if IsEnemy and not IsBoss and Actor.AutoPossessAI == 1 then
                        Actor.AutoPossessAI = 3
                    end
                    if IsBoss then
                        Actor.AutoPossessAI = 0
                    end
                    if IsBossTrigger then
                        Actor:SetActorEnableCollision(false)
                    end
                    local Height = IsStrongFan and Properties.FanHeight
                    local HasFanHeight = type(Height) == "number" and Height == Height
                        and Height > -math.huge and Height < math.huge
                    RestoreFloatProperties(Actor, Properties, IsStrongFan, IsPiston)
                    if Transform.ActualJumpPoints or Transform.PhaseShiftPoints then
                        CreatedTargetPoints = {}
                        RestoreTargetPointProperties(Bridge, Actor, Class, Transform, CreatedTargetPoints)
                    end
                    ConfigureShurikenRiftDuration(Actor, Class, Properties)
                    if IsBulletTime then
                        local Configured, Error = pcall(ConfigureBulletTimeRiftDuration, Actor, Properties.TimeToActivateRift)
                        if not Configured then LogWarn("Could not configure Bullet Time duration: " .. tostring(Error)) end
                    end
                    local Finished = Bridge:FinishSpawnSceneActor(Actor, Transform.Location, Transform.Rotation, Transform.Scale)
                    if Finished and Finished:IsValid() and HasFanHeight then
                        ApplyFanHeight(Finished, Height)
                        LogDebug("Applied FanHeight=" .. Height .. " to Strong_spinning_fan_up.trigger")
                    end
                    return Finished
                end
                return Bridge:SpawnEnemyActor(Class, Transform.Location, Transform.Rotation, Transform.Scale)
            end)
            if not Ok or not Result or not Result:IsValid() then
                if Actor and Actor:IsValid() then
                    pcall(function() Actor:K2_DestroyActor() end)
                end
                for _, Point in ipairs(CreatedTargetPoints or {}) do
                    if Point:IsValid() then pcall(function() Point:K2_DestroyActor() end) end
                end
                LogWarn("Blueprint Spawn Actor failed: " .. tostring(Result))
                return nil
            end
            Actor = Result
        else
            Actor = SpawnImportedNativeActor(World, Class, Transform)
        end
        if not Actor or not Actor:IsValid() then
            return nil
        end
        pcall(function()
            Actor.RootComponent:SetMobility(2)
        end)
        ApplyScale(Actor, Transform.Scale)
        if IsLaser then
            RestoreLaserVisibility(Actor)
        end
        if IsPiston then
            local Configured, Error = pcall(InitializePistonTravel, Actor)
            if not Configured then LogWarn("Could not initialize Piston_Killing travel: " .. tostring(Error)) end
        end
        if IsEnemy then
            Actor:ActivateMovementComponent()
        end
        return Actor
    end
    local function ReadTargetPointList(Value)
        return type(Value) == "table" and #Value > 0 and Value or nil
    end
    local function ReadTransform(Value)
        local Location = ReadVector(Value and Value.location)
        local Rotation = ReadRotator(Value and Value.rotation)
        local Scale = ReadVector(Value and Value.scale)
        if Scale.X == 0 then Scale.X = 1 end
        if Scale.Y == 0 then Scale.Y = 1 end
        if Scale.Z == 0 then Scale.Z = 1 end
        return { Location = Location, Rotation = Rotation, Scale = Scale,
            FloatProperties = Value and (Value.floatProperties or Value.FloatProperties),
            ActualJumpPoints = Value and ReadTargetPointList(Value.actualJumpPoints or Value.ActualJumpPoints),
            PhaseShiftPoints = Value and ReadTargetPointList(Value.phaseShiftPoints or Value.PhaseShiftPoints) }
    end
    local function ImportAssetsFromFile(Self, JsonPath, WorldOverride)
        local Data, Error = ReadJsonFile(JsonPath)
        if not Data then
            LogError("Failed to read JSON: " .. tostring(Error))
            return
        end
        local Assets = Data.assets
        if type(Assets) ~= "table" then
            LogWarn("JSON has no assets array")
            return
        end
        local World = WorldOverride
        if not World or not World:IsValid() then
            World = GetWorld(Self)
        end
        if not World then
            LogWarn("Cannot import: world is not valid")
            return
        end
        local StaticMeshActorClass = StaticFindObject("/Script/Engine.StaticMeshActor")
        local BackfaceClass, GetBackfaceMaterials = GetBackfaceAssets()
        local SkeletalMeshActorClass = StaticFindObject("/Script/Engine.SkeletalMeshActor")
        local ActorClass = StaticFindObject("/Script/Engine.Actor")
        local PlayerStartClass = StaticFindObject("/Script/Engine.PlayerStart")
        local Spawned = 0
        local NavigationBounds = { Min = {}, Max = {} }
        local ImportedSpiders = {}
        local SpiderClass = StaticFindObject("/Script/Ghostrunner.EnemySpiderCharacter")
        local SpawnedPlayerStart
        local HelClass = StaticFindObject("/Script/Ghostrunner.BossGhostrunnerCharacter")
        local HasHel = false
        for _, Record in ipairs(Assets) do
            local AssetPath = AsString(Record.assetPath or Record.AssetPath)
            local AssetType = string.lower(AsString(Record.assetType or Record.AssetType) or "")
            local Transforms = Record.transforms or Record.Transforms
            if not AssetPath then
                LogWarn("Skipping asset record without assetPath")
            elseif type(Transforms) ~= "table" then
                LogWarn("Skipping asset without transforms: " .. AssetPath)
            else
                local IsStatic = AssetType == "staticmesh" or
                    (AssetType == "" and not AssetPath:match("_C$"))
                local IsSkeletal = AssetType == "skeletalmesh"
                local IsClass = AssetType == "blueprintclass" or AssetType == "actorclass" or
                    (AssetType == "" and AssetPath:match("_C$") ~= nil)
                LogDebug("Importing asset: " .. AssetPath .. " type=" .. AssetType)
                local LoadedObject = nil
                if IsStatic or IsSkeletal then
                    LoadedObject = FindOrLoadObject(AssetPath)
                    if not LoadedObject then
                        LogWarn("Asset not found: " .. AssetPath)
                    end
                elseif IsClass then
                    LoadedObject = FindOrLoadObject(AssetPath)
                    if not LoadedObject or not LoadedObject:IsValid() then
                        LogWarn("Class not found: " .. AssetPath)
                        LoadedObject = nil
                    elseif LoadedObject:type() ~= "UClass" or not LoadedObject:IsChildOf(ActorClass) then
                        LogWarn("Not an Actor class, skipping: " .. AssetPath)
                        LoadedObject = nil
                    end
                else
                    LogWarn("Unknown asset type: " .. AssetType .. " for " .. AssetPath)
                end
                if LoadedObject then
                    local IsSky = AssetPath:lower():find("/sky/", 1, true)
                    local BackfaceMaterials
                    if IsStatic and not IsSky and GetBackfaceMaterials then
                        local Ok, Result = pcall(GetBackfaceMaterials, LoadedObject)
                        if Ok then
                            BackfaceMaterials = Result
                        else
                            LogWarn("Could not read UGC material slots for " .. AssetPath .. ": " .. tostring(Result))
                        end
                    end
                    local IsPlayerStart = IsClass and LoadedObject:IsChildOf(PlayerStartClass)
                    for _, RawTransform in ipairs(Transforms) do
                        local Transform = ReadTransform(RawTransform)
                        LogDebug(string.format("Spawning %s at (%.1f, %.1f, %.1f)", AssetPath,
                            Transform.Location.X, Transform.Location.Y, Transform.Location.Z))
                        local Actor = nil
                        if IsStatic and StaticMeshActorClass and StaticMeshActorClass:IsValid() then
                            local Class = BackfaceMaterials and BackfaceClass or StaticMeshActorClass
                            Actor = SpawnStaticMesh(World, Class, LoadedObject, Transform, BackfaceMaterials)
                        elseif IsSkeletal and SkeletalMeshActorClass and SkeletalMeshActorClass:IsValid() then
                            Actor = SpawnSkeletalMesh(World, SkeletalMeshActorClass, LoadedObject, Transform)
                        elseif IsClass then
                            local IsBlueprint = AssetType == "blueprintclass" or AssetPath:match("_C$") ~= nil
                            Actor = SpawnClass(World, LoadedObject, Transform, IsBlueprint)
                        end
                        if Actor then
                            Spawned = Spawned + 1
                            if not HasHel and IsClass and HelClass and HelClass:IsValid() then
                                HasHel = LoadedObject:IsChildOf(HelClass)
                            end
                            if IsClass and SpiderClass and SpiderClass:IsValid() and LoadedObject:IsChildOf(SpiderClass) then
                                ImportedSpiders[#ImportedSpiders + 1] = Actor
                            end
                            if not IsSky then
                                Navigation.IncludeBounds(NavigationBounds, Actor)
                            end
                            if IsPlayerStart and not SpawnedPlayerStart then
                                SpawnedPlayerStart = Actor
                            end
                            LogDebug("Spawn returned: " .. tostring(Actor:GetFullName()))
                        else
                            LogWarn("Spawn failed: " .. AssetPath)
                        end
                    end
                end
            end
        end
        Navigation.Update(World, NavigationBounds)
        Navigation.InitializeSpiders(World, ImportedSpiders, NavigationBounds)
        Log(string.format("Imported %d actors from %s", Spawned, JsonPath))
        return SpawnedPlayerStart, true, HasHel
    end
    M.Scene.Import = ImportAssetsFromFile
end


-- 读取 Json ，将 项目名、作者、版本 赋予给 ModActor
do
    local Config = M.Config
    local Util = M.Util
    local JsonFiles = M.JsonFiles
    local ActorRegistry = M.ActorRegistry
    local Log = Util.Log
    local LogDebug = Util.LogDebug
    local LogWarn = Util.LogWarn
    local LogError = Util.LogError
    local AsString = Util.AsString
    local ReadJsonFile = JsonFiles.ReadJsonFile
    local CollectJsonFiles = JsonFiles.CollectJsonFiles
    local CollectJsonFilesFromPath = JsonFiles.CollectJsonFilesFromPath
    local GetJsonDirectory = JsonFiles.GetJsonDirectory
    local ResolveJsonPath = JsonFiles.ResolveJsonPath
    local function ReadMetadata(Data)
        if type(Data) ~= "table" then
            return "", "", ""
        end
        local ProjectName = Data.projectName or Data.ProjectName or ""
        local Author = Data.author or Data.Author or ""
        local Version = Data.version or Data.Version or ""
        if type(ProjectName) ~= "string" then ProjectName = tostring(ProjectName) end
        if type(Author) ~= "string" then Author = tostring(Author) end
        if type(Version) ~= "string" then Version = tostring(Version) end
        return ProjectName, Author, Version
    end
    local function OutputMetadata(Self, ProjectName, Author, Version)
        local Setter = Self and Self[Config.EVENT_SET_METADATA]
        if Setter and Setter:IsValid() then
            local ColonOk = pcall(function()
                Self:LuaSetSceneMetadata(ProjectName, Author, Version)
            end)
            if ColonOk then
                return true
            end
            local Ok, Error = pcall(function()
                Self:CallFunction(Setter, ProjectName, Author, Version)
            end)
            if Ok then
                return true
            end
            LogWarn("LuaSetSceneMetadata call failed: " .. tostring(Error))
        end
        local VariableOk = pcall(function()
            Self.SceneProjectName = ProjectName
            Self.SceneAuthor = Author
            Self.SceneVersion = Version
        end)
        if not VariableOk then
            LogWarn("Could not output metadata. Add a LuaSetSceneMetadata custom event or SceneProjectName/SceneAuthor/SceneVersion variables")
        end
        return VariableOk
    end
    local function GetMetadataFromFile(Self, JsonPath)
        local Data, Error = ReadJsonFile(JsonPath)
        if not Data then
            LogError("Failed to read JSON: " .. tostring(Error))
            return
        end
        local ProjectName, Author, Version = ReadMetadata(Data)
        OutputMetadata(Self, ProjectName, Author, Version)
        Log(string.format("Metadata: ProjectName=%s Author=%s Version=%s", ProjectName, Author, Version))
    end
    local function CallNoArgEvent(Self, EventName)
        if EventName == Config.EVENT_CLEAR_FILES then
            local DirectOk = pcall(function()
                Self:LuaClearSceneJsonFiles()
            end)
            if DirectOk then
                return true
            end
        end
        local Function = Self and Self[EventName]
        if not Function or not Function:IsValid() then
            return false
        end
        local Ok = pcall(function()
            Self:CallFunction(Function)
        end)
        return Ok
    end
    local function CallStringEvent(Self, EventName, Value)
        if EventName == Config.EVENT_ADD_FILE then
            local DirectOk = pcall(function()
                Self:LuaAddSceneJsonFile(Value)
            end)
            if DirectOk then
                return true
            end
        end
        local Function = Self and Self[EventName]
        if not Function or not Function:IsValid() then
            return false
        end
        local Ok = pcall(function()
            Self:CallFunction(Function, Value)
        end)
        return Ok
    end
    local function OnListFilesEvent(Self)
        Self = ActorRegistry.EffectiveSelf(Self)
        if not Self then
            LogWarn("LuaListSceneJsonFiles could not resolve the current ModActor")
            return
        end
        local SelfName = "unknown"
        pcall(function()
            SelfName = Self:GetFullName()
        end)
        LogDebug("LuaListSceneJsonFiles Self=" .. SelfName)
        local Directory = GetJsonDirectory()
        local Files = {}
        if Directory then
            CollectJsonFiles(Directory, Files)
            if #Files == 0 and Directory.__absolute_path then
                CollectJsonFilesFromPath(Directory.__absolute_path, Files)
            end
        end
        if #Files == 0 then
            CollectJsonFilesFromPath(Config.FALLBACK_JSON_FOLDER, Files)
        end
        if #Files == 0 and not Directory then
            LogWarn("JSON folder not found: Content/Paks/GhostrunnerUGC")
        end
        table.sort(Files, function(A, B)
            return A:lower() < B:lower()
        end)
        if not CallNoArgEvent(Self, Config.EVENT_CLEAR_FILES) then
            pcall(function()
                Self:LuaClearSceneJsonFiles()
            end)
        end
        local Added = 0
        for _, FileName in ipairs(Files) do
            if CallStringEvent(Self, Config.EVENT_ADD_FILE, FileName) then
                Added = Added + 1
            else
                local Ok = pcall(function()
                    Self:LuaAddSceneJsonFile(FileName)
                end)
                if Ok then
                    Added = Added + 1
                end
            end
        end
        local Array = Self.SceneJsonFiles
        local ArrayType = "nil"
        local ArrayLength = "unknown"
        pcall(function()
            ArrayType = tostring(Array:type())
        end)
        pcall(function()
            ArrayLength = tostring(#Array)
        end)
        Log(string.format("Found %d JSON files in Content/Paks/GhostrunnerUGC; added %d; array type=%s length=%s",
            #Files, Added, ArrayType, ArrayLength))
    end
    local function OnGetMetadataEvent(Self, JsonPath)
        Self = ActorRegistry.EffectiveSelf(Self)
        local Path = ResolveJsonPath(Self, JsonPath)
        LogDebug("LuaGetSceneMetadata -> " .. Path)
        GetMetadataFromFile(Self, Path)
    end
    M.SceneIO.OnListFilesEvent = OnListFilesEvent
    M.SceneIO.OnGetMetadataEvent = OnGetMetadataEvent
end


-- Boss 战 UI 处理
do
    local WorldAPI = M.World
    local BossUI = M.BossUI
    local HiddenUGCBossPanels = {}
    local UGCBossPresentation
    local function IsReady(Panel)
        return Panel and Panel:IsValid() and Panel.TxtName and Panel.TxtName:IsValid()
            and Panel.MatHealthDynamic and Panel.MatHealthDynamic:IsValid()
    end
    local function GetPanels(World)
        local Panels = {}
        local WorldAddress = World:GetAddress()
        for _, HUD in ipairs(FindAllOf("PanelHUD") or {}) do
            if HUD:IsValid() then
                local HUDWorld = HUD:GetWorld()
                local Panel = HUD.PanelBoss
                if HUDWorld and HUDWorld:IsValid() and HUDWorld:GetAddress() == WorldAddress
                    and IsReady(Panel) then
                    Panels[#Panels + 1] = Panel
                end
            end
        end
        return Panels
    end
    local function RestorePanels()
        for _, Hidden in ipairs(HiddenUGCBossPanels) do
            if Hidden.Panel:IsValid() then
                Hidden.Panel:SetVisibility(Hidden.Visibility)
            end
        end
        HiddenUGCBossPanels = {}
    end
    local function EnableBossTriggers(World)
        local WorldAddress = World:GetAddress()
        for _, Trigger in ipairs(FindAllOf("BP_StartBossFight_C") or {}) do
            if Trigger:IsValid() then
                local TriggerWorld = Trigger:GetWorld()
                if TriggerWorld and TriggerWorld:IsValid() and TriggerWorld:GetAddress() == WorldAddress then
                    Trigger:SetActorEnableCollision(true)
                end
            end
        end
    end
    function BossUI.GetPanels(World)
        return GetPanels(World)
    end
    function BossUI.RestorePanels()
        RestorePanels()
    end
    function BossUI.ClearPresentation()
        UGCBossPresentation = nil
    end
    function BossUI.CapturePanel(Panel)
        HiddenUGCBossPanels[#HiddenUGCBossPanels + 1] = {
            Panel = Panel,
            Visibility = Panel:GetVisibility(),
        }
    end
    function BossUI.ResetIfOutsideUGC(Actor)
        if not Actor or (not UGCBossPresentation and #HiddenUGCBossPanels == 0) then
            return
        end
        local World = WorldAPI.GetWorld(Actor)
        if World and not WorldAPI.IsMapUGC(World) then
            UGCBossPresentation = nil
            RestorePanels()
        end
    end
    function BossUI.PrepareForMapImport(World)
        UGCBossPresentation = nil
        RestorePanels()
        for _, BossPanel in ipairs(GetPanels(World)) do
            BossPanel:HideInstant()
            BossUI.CapturePanel(BossPanel)
            BossPanel:SetVisibility(1)
        end
        EnableBossTriggers(World)
    end
    local function UpdatePanel(Panel, Data)
        local Localization = StaticFindObject("/Script/Ghostrunner.Default__LocalizationManager")
        local Database = Localization and Localization:IsValid() and Localization:GetDatabase()
        local Name = Database and Database:IsValid() and Database.Boss[Data.Name]:ToString()
        local TextLibrary = StaticFindObject("/Script/Engine.Default__KismetTextLibrary")
        if TextLibrary and TextLibrary:IsValid() then
            local Text = TextLibrary:Conv_StringToText(Name and Name ~= "" and Name or Data.DisplayName)
            Panel:UpdateName(Text)
        end
        Panel:UpdateSeparators(Data.Separators)
        if not Data.UsesJumpPoints then Panel:HidePosture() end
    end
    function BossUI.SetHUD(World, Data)
        RestorePanels()
        UGCBossPresentation = { World = World:GetAddress(), Data = Data }
        for _, Panel in ipairs(GetPanels(World)) do
            UpdatePanel(Panel, Data)
        end
    end
    function BossUI.SyncOnShow(World, Panel)
        local Presentation = UGCBossPresentation
        if Presentation and Presentation.World == World:GetAddress() and IsReady(Panel) then
            UpdatePanel(Panel, Presentation.Data)
        end
    end
end


-- 预加载处决动画，然后处决的时候播放
do
    local UEHelpers = require("UEHelpers")
    local Util = M.Util
    local WorldAPI = M.World
    local AssetsAPI = M.Assets
    local BossUI = M.BossUI
    local Log = Util.Log
    local LogDebug = Util.LogDebug
    local LogWarn = Util.LogWarn
    local LogError = Util.LogError
    local ReadVector = Util.ReadVector
    local ReadRotator = Util.ReadRotator
    local SetObjectArray = Util.SetObjectArray
    local SpawnAt = AssetsAPI.SpawnAt
    local FindOrLoadObject = AssetsAPI.FindOrLoadObject
    local GetPlayerControllerForWorld = WorldAPI.GetPlayerControllerForWorld
    local GetWorld = WorldAPI.GetWorld
    local IsMapUGC = WorldAPI.IsMapUGC
    local PollOnGameThread = WorldAPI.PollOnGameThread
    local HelExecutionActors = {
        { Name = "Origin", Kind = "TargetPoint" },
        { Name = "Ghostrunner", Kind = "TargetPoint",
            Parent = "Origin", Location = { -12.7812, -18.2188, 82.1384 }, Rotation = { 0, -132.826, 0 } },
        { Name = "CameraTranslation", Kind = "TargetPoint",
            Parent = "Ghostrunner", Location = { 48.5625, -14.875, 10.8523 } },
        { Name = "CameraRotation", Kind = "TargetPoint",
            Parent = "CameraTranslation", Rotation = { 0, 0.113194, 0 } },
        { Name = "Camera", Kind = "CineCameraActor",
            Parent = "CameraRotation", Location = { 25.1962, -0.0887852, -0.510986 }, Rotation = { 0, 1.02453e-05, 0 } },
        { Name = "PlayerHands", Kind = "SkeletalMeshActor",
            Parent = "Ghostrunner", Location = { 60.7032, -13.3172, -146.412 }, Rotation = { 0, -90, 0 }, Mesh = "/Game/Visual/Characters/FFP_View_Models/GhostRunner_VM_Hands/SK_GhostRunner_VM_Hands.SK_GhostRunner_VM_Hands" },
        { Name = "Hel", Kind = "TargetPoint",
            Parent = "Origin" },
        { Name = "HelBody", Kind = "SkeletalMeshActor",
            Parent = "Hel", Rotation = { 0, -180, 0 }, Mesh = "/Game/Visual/Characters/Enemy_Boss_Ghostrunner/Boss_02/SK_Boss2_mb_v4.SK_Boss2_mb_v4", Hidden = true },
        { Name = "SeveredBody", Kind = "SkeletalMeshActor",
            Parent = "Hel", Location = { 0, 0, -1.99097 }, Rotation = { 0, -180, 0 }, Mesh = "/Game/Visual/Characters/Enemy_Boss_Ghostrunner/Boss_02/Cut/SK_Boss2_mb_v4_Cut_Top_01b.SK_Boss2_mb_v4_Cut_Top_01b" },
        { Name = "HeadControl", Kind = "TargetPoint",
            Parent = "Origin", Location = { -74.9544, -49.455, 18.9863 }, Rotation = { -67.4857, 75.5008, -53.2506 } },
        { Name = "HelHead", Kind = "SkeletalMeshActor",
            Parent = "HeadControl", Location = { 0.00111389, 0.0116014, -178.001 }, Rotation = { 0, -180, 0 }, Mesh = "/Game/Visual/Characters/Enemy_Boss_Ghostrunner/Boss_02/Cut/SK_Boss2_mb_v4_Cut_Top_01a.SK_Boss2_mb_v4_Cut_Top_01a", Hidden = true },
        { Name = "HeldHeadControl", Kind = "TargetPoint",
            Parent = "PlayerHands", Location = { 1.66, -1.64573, -3.77252 }, Rotation = { 31.8484, 145.507, -13.4472 }, Socket = "Weapon_l" },
        { Name = "HeldHead", Kind = "SkeletalMeshActor",
            Parent = "HeldHeadControl", Location = { 0.00119019, -0.00801086, -177.986 }, Rotation = { -9.56226e-05, -180, -6.10351e-05 }, Mesh = "/Game/Visual/Characters/Enemy_Boss_Ghostrunner/Boss_02/Cut/SK_Boss2_mb_v4_Cut_Top_01a.SK_Boss2_mb_v4_Cut_Top_01a" },
        { Name = "HelSwordHandle", Kind = "SkeletalMeshActor",
            Parent = "HelBody", Location = { -0.442377, 0, 0 }, Rotation = { -0.00157094, -90.0001, 90.0001 }, Socket = "weapon_bone", Mesh = "/Game/Visual/Characters/Hero_Swords/Parts/SK_Sword_04_Handle.SK_Sword_04_Handle", Hidden = true },
        { Name = "HelSwordBlade", Kind = "SkeletalMeshActor",
            Parent = "HelSwordHandle", Rotation = { 0, 2.04906e-05, -4.78113e-05 }, Socket = "Root", Mesh = "/Game/Visual/Characters/Hero_Swords/Parts/SK_Sword_04_Blade.SK_Sword_04_Blade", Hidden = true },
        { Name = "OffhandSwordHandle", Kind = "SkeletalMeshActor",
            Parent = "PlayerHands", Location = { -3.59996, 0.0421984, 1.46988 }, Rotation = { -6.14717e-05, -179.993, -90.0015 }, Socket = "Weapon_l", Mesh = "/Game/Visual/Characters/Hero_Swords/Parts/SK_Sword_04_Handle.SK_Sword_04_Handle", Hidden = true },
        { Name = "OffhandSwordBlade", Kind = "SkeletalMeshActor",
            Parent = "OffhandSwordHandle", Rotation = { -1.36604e-05, 5.46415e-05, -0.000133189 }, Socket = "Root", Mesh = "/Game/Visual/Characters/Hero_Swords/Parts/SK_Sword_04_Blade.SK_Sword_04_Blade", Hidden = true },
        { Name = "PlayerSword", Kind = "CinematicSword",
            Parent = "PlayerHands", Rotation = { -0.00595592, -151.03, -90.0105 }, Socket = "Weapon_r", Hidden = true },
        { Name = "HeadScanner", Kind = "SkeletalMeshActor",
            Parent = "PlayerHands", Socket = "ring_01_r", Mesh = "/Game/Visual/Props/Interactive/Head_Scan_Mesh/SK_Head_Scan_Mesh.SK_Head_Scan_Mesh", Hidden = true },
    }
    local HelExecutionBridge = "/Game/Mods/GhostrunnerUGC/BP_UGCHelSequenceBridge.BP_UGCHelSequenceBridge_C"
    local HelExecutionSequence = "/Game/Cinematic/Level_Sequences/BossHel/CS_BossHelEnding.CS_BossHelEnding"
    local HelExecutionClassPaths = {
        TargetPoint = "/Script/Engine.TargetPoint",
        CineCameraActor = "/Script/CinematicCamera.CineCameraActor",
        SkeletalMeshActor = "/Script/Engine.SkeletalMeshActor",
        CinematicSword = "/Game/Cinematic/BP_CinematicSword.BP_CinematicSword_C",
    }
    local ActiveHelExecution
    local HelExecutionAssets
    local function PreloadHelExecution(World)
        local WorldAddress = World:GetAddress()
        if HelExecutionAssets and HelExecutionAssets.WorldAddress == WorldAddress
            and HelExecutionAssets.Bridge:IsValid() then
            return
        end
        local BridgeClass = FindOrLoadObject(HelExecutionBridge)
        assert(BridgeClass and BridgeClass:IsValid(), "Hel's binding bridge is unavailable")
        local Bridge = SpawnAt(World, BridgeClass, ReadVector(), ReadRotator())
        assert(Bridge and Bridge:IsValid(), "could not spawn Hel's binding bridge")
        Bridge:SetActorEnableCollision(false)
        Bridge:SetActorHiddenInGame(true)
        local Ok, Assets = pcall(function()
            local References = {}
            local Loaded = {}
            local function Load(Path, Optional)
                if Loaded[Path] then return Loaded[Path] end
                local Asset
                if Path:sub(1, 8) == "/Script/" then
                    Asset = StaticFindObject(Path)
                else
                    Bridge:LoadHelExecutionAsset(Path)
                    Asset = Bridge.LoadedExecutionAsset
                end
                if Asset and Asset:IsValid() then
                    Loaded[Path] = Asset
                    References[#References + 1] = Asset
                    return Asset
                end
                assert(Optional, "missing asset " .. Path)
            end
            local Prepared = {
                Bridge = Bridge,
                WorldAddress = WorldAddress,
                Sequence = Load(HelExecutionSequence),
                HostClass = Load("/Script/LevelSequence.LevelSequenceActor"),
                FOVClass = Load("/Game/Mods/GhostrunnerUGC/BP_UGCHelExecutionFOV.BP_UGCHelExecutionFOV_C", true),
                Classes = {},
                Meshes = {},
            }
            for _, Definition in ipairs(HelExecutionActors) do
                Prepared.Classes[Definition.Kind] = Load(HelExecutionClassPaths[Definition.Kind])
                if Definition.Mesh then Prepared.Meshes[Definition.Mesh] = Load(Definition.Mesh) end
            end
            local Buffer = Bridge.ExecutionAssets
            SetObjectArray(Buffer, References)
            assert(#Buffer == #References, "the execution asset holder is incomplete")
            return Prepared
        end)
        if not Ok then
            Bridge:K2_DestroyActor()
            error(Assets)
        end
        HelExecutionAssets = Assets
        Log("Prepared Hel's execution assets before combat")
    end
    local function RemoveDefeatedHel(Boss)
        if Boss:IsValid() then
            Boss:SetActorEnableCollision(false)
            Boss:SetActorHiddenInGame(true)
            Boss:K2_DestroyActor()
        end
    end
    local function ApplyHelExecutionFOV(State, PC, Player, Class)
        local Managers = StaticFindObject("/Script/Ghostrunner.Default__ManagersLibrary")
        local Events = Managers and Managers:IsValid() and Managers:EventSystem()
        local Settings = Events and Events:IsValid() and Events.Settings
        local Graphics = Settings and Settings:IsValid() and Settings.Graphics
        local FOV = Graphics and Graphics:IsValid() and Graphics:GetFOV() or Player.DefaultFOV
        if type(FOV) ~= "number" or FOV <= 0 or FOV >= 180 or FOV ~= FOV then return end
        local CameraManager = PC.PlayerCameraManager
        if not CameraManager or not CameraManager:IsValid() or not Class or not Class:IsValid() then
            LogWarn("Could not apply the graphics FOV to Hel's execution camera")
            return
        end
        local Modifier = CameraManager:AddNewCameraModifier(Class)
        if Modifier and Modifier:IsValid() then
            State.CameraManager = CameraManager
            State.FOVModifier = Modifier
            Modifier.ExecutionFOV = FOV
        end
    end
    local function PlayHelFinalHitSound(Location)
        local SoundManager = StaticFindObject("/Script/Ghostrunner.Default__SoundManager")
        local Database = SoundManager and SoundManager:IsValid() and SoundManager:GetBossGhostrunnerSoundDatabase()
        local Hit = Database and Database:IsValid() and Database.BossSounds.Hitted
        if Hit and Hit:IsValid() then
            SoundManager:PlaySFX(Hit, Location, true, 1, 1, 0, nil, nil, true)
        end
    end
    local function PlayHelExecution(World, Boss, PlayFinalHitSound)
        local WorldAddress = World:GetAddress()
        local PC = GetPlayerControllerForWorld(World)
        local Player = PC and PC.Pawn
        if not Player or not Player:IsValid()
            or (ActiveHelExecution and ActiveHelExecution.WorldAddress == WorldAddress) then
            RemoveDefeatedHel(Boss)
            return
        end
        local Position = Player:K2_GetActorLocation()
        local HitLocation = PlayFinalHitSound and Boss:IsValid() and Boss:K2_GetActorLocation() or Position
        local Rotation = Player:K2_GetActorRotation()
        local ControlRotation = PC:GetControlRotation()
        local StagePosition = {
            X = Position.X,
            Y = Position.Y,
            Z = Position.Z - Player.CapsuleComponent:GetScaledCapsuleHalfHeight(),
        }
        local StageRotation = { Pitch = 0, Yaw = ControlRotation.Yaw + 132.826, Roll = 0 }
        local State = {
            WorldAddress = WorldAddress,
            Actors = {},
            Rig = {},
            ViewTarget = PC:GetViewTarget(),
            Hidden = Player.bHidden,
            Collision = Player:GetActorEnableCollision(),
        }
        local Movement = Player.CharacterMovement
        local MovementMode, CustomMovementMode = Movement.MovementMode, Movement.CustomMovementMode
        local function Finish()
            if ActiveHelExecution == State then ActiveHelExecution = nil end
            local Sequence = State.SequencePlayer
            if Sequence and Sequence:IsValid() and (Sequence:IsPlaying() or Sequence:IsPaused()) then
                Sequence:Stop()
            end
            local CameraManager, Modifier = State.CameraManager, State.FOVModifier
            if CameraManager and CameraManager:IsValid() and Modifier and Modifier:IsValid() then
                CameraManager:RemoveCameraModifier(Modifier)
            end
            local CurrentWorld = GetWorld(UEHelpers.GetGameInstance())
            if CurrentWorld and CurrentWorld:IsValid() and CurrentWorld:GetAddress() == WorldAddress
                and PC:IsValid() then
                if State.Cinematic then
                    PC:SetCinematicMode(false, false, false, true, true)
                elseif State.InputLocked then
                    PC:SetIgnoreMoveInput(false)
                    PC:SetIgnoreLookInput(false)
                end
                local Pawn = PC.Pawn
                if State.PlayerFrozen and Player:IsValid() and Pawn and Pawn:IsValid()
                    and Pawn:GetAddress() == Player:GetAddress() then
                    Player:K2_SetActorLocationAndRotation(Position, Rotation, false, {}, true)
                    Player:SetActorHiddenInGame(State.Hidden)
                    Player:SetActorEnableCollision(State.Collision)
                    Movement:SetMovementMode(MovementMode, CustomMovementMode)
                    local View = State.ViewTarget and State.ViewTarget:IsValid() and State.ViewTarget or Player
                    PC:SetViewTargetWithBlend(View, 0, 0, 0, false)
                    PC:SetControlRotation(ControlRotation)
                end
            end
            for Index = #State.Actors, 1, -1 do
                local Actor = State.Actors[Index]
                if Actor:IsValid() then Actor:K2_DestroyActor() end
            end
            if not State.BossRemoved then RemoveDefeatedHel(Boss) end
        end
        local function SpawnStageActor(Class, At, Facing)
            local Actor = SpawnAt(World, Class, At, Facing)
            assert(Actor and Actor:IsValid(), "could not spawn " .. Class:GetFullName())
            State.Actors[#State.Actors + 1] = Actor
            Actor:SetActorEnableCollision(false)
            local Root = Actor.RootComponent
            if Root and Root:IsValid() then Root:SetMobility(2) end
            return Actor
        end
        local Ok, Error = pcall(function()
            local Assets = HelExecutionAssets
            assert(Assets and Assets.WorldAddress == WorldAddress and Assets.Bridge:IsValid(),
                "Hel's execution assets were not prepared for this map")
            local Host = SpawnStageActor(Assets.HostClass, StagePosition, StageRotation)
            Host:SetSequence(Assets.Sequence)
            local SequencePlayer = Host:GetSequencePlayer()
            assert(SequencePlayer and SequencePlayer:IsValid(), "the Hel sequence player did not initialize")
            State.SequencePlayer = SequencePlayer
            local BindingActors = {}
            for _, Definition in ipairs(HelExecutionActors) do
                local Actor = SpawnStageActor(Assets.Classes[Definition.Kind], StagePosition, StageRotation)
                State.Rig[Definition.Name] = Actor
                if Definition.Mesh then
                    local Mesh = Assets.Meshes[Definition.Mesh]
                    Actor.SkeletalMeshComponent:SetSkeletalMesh(Mesh, true)
                    Actor.SkeletalMeshComponent.VisibilityBasedAnimTickOption = 0
                end
                if Definition.Parent then
                    local Parent = State.Rig[Definition.Parent]
                    assert(Actor.RootComponent:K2_AttachToComponent(Parent.RootComponent, UEHelpers.FindOrAddFName(Definition.Socket or "None"),
                        0, 0, 0, false), "could not attach " .. Definition.Name)
                    local L = Definition.Location or { 0, 0, 0 }
                    local R = Definition.Rotation or { 0, 0, 0 }
                    Actor:K2_SetActorRelativeLocation({ X = L[1], Y = L[2], Z = L[3] }, false, {}, true)
                    Actor:K2_SetActorRelativeRotation({ Pitch = R[1], Yaw = R[2], Roll = R[3] }, false, {}, true)
                end
                Actor:SetActorHiddenInGame(Definition.Hidden == true)
                BindingActors[#BindingActors + 1] = Actor
            end
            Assets.Bridge:BindHelExecutionActors(Host, table.unpack(BindingActors))
            assert(#Host.BindingOverrides.BindingData == #BindingActors, "Sequencer did not bind all execution actors")
            State.Rig.Camera.CameraComponent.PostProcessBlendWeight = 0
            SequencePlayer:SetFrameRange(11, 533)
            State.PlayerFrozen = true
            if PC.bCinematicMode then
                State.InputLocked = true
                PC:SetIgnoreMoveInput(true)
                PC:SetIgnoreLookInput(true)
            else
                State.Cinematic = true
                PC:SetCinematicMode(true, false, false, true, true)
            end
            Player:SetActorEnableCollision(false)
            Player:SetActorHiddenInGame(true)
            Movement:StopMovementImmediately()
            Movement:DisableMovement()
            RemoveDefeatedHel(Boss)
            State.BossRemoved = true
            local FOVApplied, FOVError = pcall(ApplyHelExecutionFOV, State, PC, Player, Assets.FOVClass)
            if not FOVApplied then LogWarn("Could not set Hel's execution FOV: " .. tostring(FOVError)) end
            SequencePlayer:Play()
            assert(SequencePlayer:IsPlaying(), "Hel's ending sequence did not start")
            PC:SetViewTargetWithBlend(State.Rig.Camera, 0, 0, 0, false)
            ActiveHelExecution = State
            if PlayFinalHitSound then
                local Played, SoundError = pcall(PlayHelFinalHitSound, HitLocation)
                if not Played then LogWarn("Could not play Hel's final hit sound: " .. tostring(SoundError)) end
            end
            Log("Playing Hel's original camera sequence in Map_UGC")
        end)
        if not Ok then
            LogError("Could not play Hel's execution: " .. tostring(Error))
            Finish()
            return
        end
        PollOnGameThread(function()
            local CurrentWorld = GetWorld(UEHelpers.GetGameInstance())
            local Sequence = State.SequencePlayer
            if not IsMapUGC(CurrentWorld) or CurrentWorld:GetAddress() ~= WorldAddress
                or not Sequence:IsValid() or (not Sequence:IsPlaying() and not Sequence:IsPaused()) then
                Finish()
                Log("Finished Hel's execution in Map_UGC")
                return true
            end
            return false
        end, 16)
    end
    local function IsHelBossBarVisible(Panel)
        if not Panel:IsValid() then return false end
        local Visibility = Panel:GetVisibility()
        return Visibility ~= 1 and Visibility ~= 2
    end
    local function HideHelBossBarThenExecute(World, Boss, Behavior, PlayFinalHitSound)
        local WorldAddress = World:GetAddress()
        BossUI.ClearPresentation()
        Boss:SetActorEnableCollision(false)
        if Behavior and Behavior:IsValid() then Behavior:StopLogic("Hel defeated") end
        local Gameplay = UEHelpers.GetGameplayStatics()
        local StartedAt = Gameplay:GetRealTimeSeconds(World)
        local Hides = {}
        for _, Panel in ipairs(BossUI.GetPanels(World)) do
            if IsHelBossBarVisible(Panel) then
                BossUI.CapturePanel(Panel)
                local Animation = Panel.OnHideAnim
                local Duration = 0
                if Animation and Animation:IsValid() then
                    Duration = math.max(0, Animation:GetEndTime() - Animation:GetStartTime())
                end
                Hides[#Hides + 1] = { Panel = Panel, Animation = Animation, Deadline = StartedAt + Duration + 0.25 }
                if not Animation or not Animation:IsValid() or not Panel:IsAnimationPlaying(Animation) then
                    Panel:Hide()
                end
            end
        end
        Log("Hel defeated; waiting for the boss bar to hide")
        PollOnGameThread(function()
            local CurrentWorld = GetWorld(UEHelpers.GetGameInstance())
            if not IsMapUGC(CurrentWorld) or CurrentWorld:GetAddress() ~= WorldAddress then
                return true
            end
            local Now = Gameplay:GetRealTimeSeconds(CurrentWorld)
            local Visible = false
            for _, Hide in ipairs(Hides) do
                local Panel, Animation = Hide.Panel, Hide.Animation
                if IsHelBossBarVisible(Panel) then
                    Visible = true
                    local Playing = Animation and Animation:IsValid() and Panel:IsAnimationPlaying(Animation)
                    if not Playing or Now >= Hide.Deadline then
                        if Playing then Panel:StopAnimation(Animation) end
                        Panel:HideInstant()
                        Panel:SetVisibility(1)
                    end
                end
            end
            if Visible or Gameplay:IsGamePaused(CurrentWorld) then return false end
            Log("Hel boss bar is hidden")
            PlayHelExecution(CurrentWorld, Boss, PlayFinalHitSound)
            return true
        end, 16)
    end
    M.Hel.Preload = PreloadHelExecution
    M.Hel.HideBossBarThenExecute = HideHelBossBarThenExecute
end


-- 启动 Boss 战
do
    local UEHelpers = require("UEHelpers")
    local Util = M.Util
    local WorldAPI = M.World
    local AssetsAPI = M.Assets
    local BossUI = M.BossUI
    local HelAPI = M.Hel
    local Log = Util.Log
    local LogDebug = Util.LogDebug
    local LogWarn = Util.LogWarn
    local LogError = Util.LogError
    local AsObject = Util.AsObject
    local ReadRotator = Util.ReadRotator
    local SetObjectArray = Util.SetObjectArray
    local SpawnAt = AssetsAPI.SpawnAt
    local GetPlayerControllerForWorld = WorldAPI.GetPlayerControllerForWorld
    local GetWorld = WorldAPI.GetWorld
    local IsMapUGC = WorldAPI.IsMapUGC
    local PollOnGameThread = WorldAPI.PollOnGameThread
    local UGCNamedBosses = {
        { NativeClass = "/Script/Ghostrunner.BossGhostrunnerCharacter", Name = "Boss2", DisplayName = "HEL", Separators = 4,
            CharacterRef = "BossGhostrunnerCharacterRef", ControllerRef = "BossGhostrunnerControllerRef",
            BlackboardWrapper = "BossGhostrunnerBlackboardWrapper", UsesJumpPoints = true },
        { NativeClass = "/Script/Ghostrunner.BossKeymasterCharacter", Name = "Boss3", DisplayName = "MARA", Separators = 3,
            CharacterRef = "BossKeymasterCharacterRef", ControllerRef = "BossKeymasterControllerRef",
            BlackboardWrapper = "BossKeymasterBlackboardWrapper" },
    }
    local function PrepareHelJumpPoints(World, Boss)
        local TargetPoint = StaticFindObject("/Script/Engine.TargetPoint")
        if not TargetPoint or not TargetPoint:IsValid() then return end
        local Origin = Boss:K2_GetActorLocation()
        local Middle = Boss.MiddleJumpPoint
        if not Middle or not Middle:IsValid() then
            Middle = SpawnAt(World, TargetPoint, Origin, ReadRotator())
            if Middle then Boss.MiddleJumpPoint = Middle end
        end
        if #Boss.InitialJumpPoints ~= 0 then return end
        local Nav = StaticFindObject("/Script/NavigationSystem.Default__NavigationSystemV1")
        local HalfHeight = Boss.CapsuleComponent:GetScaledCapsuleHalfHeight()
        local Points = {}
        if Nav and Nav:IsValid() then
            local Yaw = math.rad(Boss:K2_GetActorRotation().Yaw)
            for Direction = 0, 7 do
                local Angle = Yaw + Direction * math.pi / 4
                for _, Radius in ipairs({1800, 1100, 700}) do
                    local Candidate = {
                        X = Origin.X + math.cos(Angle) * Radius,
                        Y = Origin.Y + math.sin(Angle) * Radius,
                        Z = Origin.Z,
                    }
                    local Surface = { X = 0, Y = 0, Z = 0 }
                    if Nav:K2_ProjectPointToNavigation(World, Candidate, Surface, nil, nil,
                        { X = 110, Y = 110, Z = 260 }) then
                        Surface.Z = Surface.Z + HalfHeight
                        local Point = SpawnAt(World, TargetPoint, Surface, ReadRotator())
                        if Point then
                            Points[#Points + 1] = Point
                            break
                        end
                    end
                end
                if #Points == 4 then break end
            end
        end
        if #Points == 0 and Middle then Points[1] = Middle end
        SetObjectArray(Boss.InitialJumpPoints, Points)
        Boss:ResetActualJumpPoints()
    end
    local function StartUGCBossBehaviorTree(Controller, Tree)
        local Behavior = Controller.BehaviorTreeComp
        assert(Behavior and Behavior:IsValid(), "the boss controller has no behavior tree component")
        if not Behavior:IsRunning() then
            local DefaultBrain = Controller.BrainComponent
            Controller.BrainComponent = Behavior
            local Ok, Started = pcall(function() return Controller:RunBehaviorTree(Tree) end)
            Controller.BrainComponent = DefaultBrain
            assert(Ok and Started and Behavior:IsRunning(), "the behavior tree failed to start")
        end
    end
    local function IsFinalHelParry(Boss)
        local RequiredBlocks = Boss.AttacksAmountFourthCombatClash
        return Boss.HealthPoints == 1 and Boss.CloseCombatClashIterator == 3
            and RequiredBlocks > 0 and Boss.PerformedAttacksAmountInCloseCombat >= RequiredBlocks
    end
    local function ResumeHelBehavior(World, Boss, Controller)
        local WorldAddress = World:GetAddress()
        local BossAddress = Boss:GetAddress()
        local Behavior = Controller.BehaviorTreeComp
        local Attempted, FinalParry, Finishing = false, false, false
        local function GetFightWorld(Game)
            local CurrentWorld = GetWorld(Game)
            if IsMapUGC(CurrentWorld) and CurrentWorld:GetAddress() == WorldAddress and Boss:IsValid() then
                return CurrentWorld
            end
        end
        local function Finish(CurrentWorld)
            if Finishing then return true end
            if UEHelpers.GetGameplayStatics():IsGamePaused(CurrentWorld) then return false end
            Finishing = true
            local PlayFinalHitSound = Boss.HealthPoints > 0
            if PlayFinalHitSound then
                Boss.HealthPoints = 0
                Log("Hel's final parry completed the fight")
            end
            HelAPI.HideBossBarThenExecute(CurrentWorld, Boss, Behavior, PlayFinalHitSound)
            return true
        end
        local Blocked = Boss.OnAttackBlocked
        local BlockPath, PreHook, PostHook
        if Blocked and Blocked:IsValid() then
            BlockPath = Blocked:GetFullName():gsub("^Function%s+", "")
            local Registered, Pre, Post = pcall(RegisterHook, BlockPath, function(Context)
                local Actor = AsObject(Context)
                if Finishing or FinalParry or not Actor or Actor:GetAddress() ~= BossAddress
                    or not IsFinalHelParry(Actor) then
                    return
                end
                FinalParry = true
                ExecuteWithDelay(1, function()
                    ExecuteInGameThread(function()
                        local CurrentWorld = GetFightWorld(UEHelpers.GetGameInstance())
                        if CurrentWorld then Finish(CurrentWorld) end
                    end)
                end)
            end)
            if Registered then
                PreHook, PostHook = Pre, Post
            else
                LogWarn("Could not watch Hel's attack-blocked event: " .. tostring(Pre))
            end
        end
        local function StopWatching()
            if PreHook and PostHook then pcall(UnregisterHook, BlockPath, PreHook, PostHook) end
            return true
        end
        PollOnGameThread(function()
            if Finishing then return StopWatching() end
            local Game = UEHelpers.GetGameInstance()
            local CurrentWorld = GetFightWorld(Game)
            if not CurrentWorld then return StopWatching() end
            if Boss.HealthPoints <= 0 or FinalParry or IsFinalHelParry(Boss) then
                if Finish(CurrentWorld) then return StopWatching() end
                return false
            end
            if not Controller:IsValid() or not Behavior:IsValid() then
                return StopWatching()
            end
            if Behavior:IsRunning() then
                Attempted = false
                return false
            end
            local Blackboard = Controller.Blackboard
            local Phase = Blackboard and Blackboard:IsValid() and Blackboard:GetValueAsEnum(Controller.BossPhase)
            local Ready = (Phase == 1 and Boss.bCanCloseCombat)
                or (Phase == 4 and Boss.bCanDash and not Boss.bIsDashing)
            if Attempted or not Ready or Boss.bIsLogicDisabled or Behavior:IsPaused()
                or UEHelpers.GetGameplayStatics():IsGamePaused(CurrentWorld) or not Game:IsPlayerAlive() then
                return false
            end
            local Owner = Boss:GetController()
            if Owner and Owner:IsValid() and Owner:GetAddress() == Controller:GetAddress() then
                Attempted = true
                local Ok, Error = pcall(StartUGCBossBehaviorTree, Controller, Boss.BehaviorTree)
                if Ok then
                    Log("Resumed Hel's behavior tree after an attack transition")
                else
                    LogWarn("Could not resume Hel's behavior tree: " .. tostring(Error))
                end
            end
            return false
        end)
    end
    local function StartUGCBossFight(World, Boss, Player, Data)
        local Tree = Boss.BehaviorTree
        assert(Tree and Tree:IsValid(), "the boss has no behavior tree")
        local Controller = Boss:GetController()
        if not Controller or not Controller:IsValid() then
            Boss:SpawnDefaultController()
            Controller = Boss:GetController()
        end
        assert(Controller and Controller:IsValid(), "the boss's controller could not be spawned")
        Boss.PlayerCharacterRef = Player
        Boss.EnemyBaseControllerRef = Controller
        Boss.BossBaseControllerRef = Controller
        Boss[Data.ControllerRef] = Controller
        Controller.PlayerCharacterRef = Player
        Controller.EnemyBaseCharacterRef = Boss
        Controller.BossBaseCharacterRef = Boss
        Controller[Data.CharacterRef] = Boss
        local Wrapper = Controller[Data.BlackboardWrapper]
        if Wrapper and Wrapper:IsValid() then
            Wrapper.SelfActor = Boss
            Wrapper.PlayerActor = Player
        end
        if Data.UsesJumpPoints then
            PrepareHelJumpPoints(World, Boss)
            if Wrapper and Wrapper:IsValid() then Wrapper.MiddleJumpPoint = Boss.MiddleJumpPoint end
        end
        StartUGCBossBehaviorTree(Controller, Tree)
        local Blackboard = Controller.Blackboard
        assert(Blackboard and Blackboard:IsValid(), "the behavior tree has no blackboard")
        Blackboard:SetValueAsObject(Controller.SelfActor, Boss)
        Blackboard:SetValueAsObject(Controller.PlayerActor, Player)
        if Data.UsesJumpPoints then
            Blackboard:SetValueAsFloat(Controller.MaxDistanceToActivateCloseCombat, Boss.MaxDistanceToActivateCloseCombat)
            Blackboard:SetValueAsFloat(Controller.MinDistanceToDeactivateFury, Boss.MinDistanceToDeactivateFury)
            Blackboard:SetValueAsEnum(Controller.CloseCombatClash, Boss.CloseCombatClashIterator)
            Blackboard:SetValueAsObject(Controller.MiddleJumpPoint, Boss.MiddleJumpPoint)
        end
        BossUI.SetHUD(World, Data)
        Boss:StartBossFight()
        if Data.UsesJumpPoints then ResumeHelBehavior(World, Boss, Controller) end
        Log("Started UGC boss fight: " .. Boss:GetFullName())
    end
    local BossFightWorld
    local BossFightRequests = {}
    local function OnSetBossAIEvent(_, BossParam)
        local Boss = AsObject(BossParam)
        if not Boss then return end
        local World = Boss:GetWorld()
        if not IsMapUGC(World) then return end
        local Data
        local Class = Boss:GetClass()
        for _, Candidate in ipairs(UGCNamedBosses) do
            local NativeClass = StaticFindObject(Candidate.NativeClass)
            if NativeClass and NativeClass:IsValid() and Class:IsChildOf(NativeClass) then
                Data = Candidate
                break
            end
        end
        if not Data then return end
        local WorldAddress = World:GetAddress()
        if BossFightWorld ~= WorldAddress then
            BossFightWorld = WorldAddress
            BossFightRequests = {}
        end
        local Requests = BossFightRequests
        local Address = Boss:GetAddress()
        local Name = Boss:GetFullName()
        if Requests[Address] == Name then return end
        Requests[Address] = Name
        local function Start()
            local CurrentWorld = GetWorld(UEHelpers.GetGameInstance())
            if not IsMapUGC(CurrentWorld) or CurrentWorld:GetAddress() ~= WorldAddress
                or not Boss:IsValid() then
                Requests[Address] = nil
                return
            end
            local PC = GetPlayerControllerForWorld(CurrentWorld)
            local Player = PC and PC.Pawn
            if not Player or not Player:IsValid() then
                Requests[Address] = nil
                return
            end
            local Ok, Error = pcall(StartUGCBossFight, CurrentWorld, Boss, Player, Data)
            if not Ok then
                Requests[Address] = nil
                LogWarn("Could not start UGC boss fight: " .. tostring(Error))
            end
        end
        ExecuteWithDelay(1, function() ExecuteInGameThread(Start) end)
    end
    M.BossFight.OnSetBossAIEvent = OnSetBossAIEvent
end


-- UGC关卡中的玩家 HUD 修复
do
    local UEHelpers = require("UEHelpers")
    local Util = M.Util
    local WorldAPI = M.World
    local BossUI = M.BossUI
    local Log = Util.Log
    local LogDebug = Util.LogDebug
    local LogWarn = Util.LogWarn
    local LogError = Util.LogError
    local GetWorld = WorldAPI.GetWorld
    local IsMapUGC = WorldAPI.IsMapUGC
    local GetPlayerControllerForWorld = WorldAPI.GetPlayerControllerForWorld
    local PollOnGameThread = WorldAPI.PollOnGameThread
    local function FindUGCHUDPanels(World, LegacyClass, GetBoundPanel)
        local Panels, Seen = {}, {}
        local WorldAddress = World:GetAddress()
        local function Add(Panel)
            if not Panel or not Panel:IsValid() then return end
            local PanelWorld = Panel:GetWorld()
            local Address = Panel:GetAddress()
            if PanelWorld and PanelWorld:IsValid() and PanelWorld:GetAddress() == WorldAddress and not Seen[Address] then
                Seen[Address] = true
                Panels[#Panels + 1] = Panel
            end
        end
        for _, HUD in ipairs(FindAllOf("PanelHUD") or {}) do
            if HUD:IsValid() then Add(GetBoundPanel(HUD)) end
        end
        for _, Panel in ipairs(FindAllOf(LegacyClass) or {}) do Add(Panel) end
        return Panels
    end
    local function RefreshDashHUD(World)
        local PC = GetPlayerControllerForWorld(World)
        local Pawn = PC and PC.Pawn
        if not Pawn or not Pawn:IsValid() then
            return false
        end
        local MaxCharges = tonumber(Pawn.DashChargesMax)
        local Charges = tonumber(Pawn.DashCharges)
        if not MaxCharges or MaxCharges < 1 or MaxCharges > 4 or not Charges then
            return false
        end
        Charges = math.max(0, math.min(Charges, MaxCharges))
        local Refreshed = false
        for _, Panel in ipairs(FindUGCHUDPanels(World, "PanelHudDash", function(HUD)
            local Crosshair = HUD.BP_PanelCrosshair
            return (Crosshair and Crosshair:IsValid() and Crosshair.PanelDash) or HUD.PanelDash
        end)) do
            local Canvas = Panel.CanvasDashOne
            if Canvas and Canvas:IsValid() then
                Panel:DashUpgradesChanged(MaxCharges)
                if Charges < MaxCharges then
                    Panel:Update(Charges, false)
                end
                Refreshed = true
            end
        end
        if Refreshed then
            LogDebug("Dash HUD synchronized with player: charges=" .. Charges .. " max=" .. MaxCharges .. "")
        end
        return Refreshed
    end
    local function QueueDashHUDRefresh(World)
        local Attempts = 0
        PollOnGameThread(function()
            if not World or not World:IsValid() then
                return true
            end
            Attempts = Attempts + 1
            local Ok, Refreshed = pcall(RefreshDashHUD, World)
            if not Ok then
                LogWarn("Dash HUD synchronization failed: " .. tostring(Refreshed))
                return true
            end
            if Refreshed then
                return true
            end
            if Attempts >= 20 then
                LogWarn("Dash HUD was not ready for synchronization in Map_UGC")
                return true
            end
            return false
        end)
    end
    local function IsGRSkillHUDPanel(Panel)
        local Class = StaticFindObject("/Script/Ghostrunner.PanelHudSkillGR")
        return Class and Class:IsValid() and Panel:IsA(Class)
    end
    local function ApplySkillHUDSelection(Panel, SkillType, StopAnimations)
        Panel.List:ForEach(function(_, Value)
            local Entry = Value:get()
            if StopAnimations then Entry:StopAnimationsAndLatentActions() end
            local Selected = tonumber(Entry.SkillType) == SkillType
            Entry.ImgEnable:SetRenderOpacity(Selected and 1 or 0)
            Entry.ImgDisable:SetRenderOpacity(Selected and 0 or 1)
            Entry.RtxtPrompt:SetRenderOpacity(Selected and 0 or 1)
        end)
    end
    local function RefreshSkillHUD(World, OnlyPanel)
        local PC = GetPlayerControllerForWorld(World)
        local Pawn = PC and PC.Pawn
        if not Pawn or not Pawn:IsValid() then return false end
        local Class = StaticFindObject("/Script/Ghostrunner.SwordSkills")
        if not Class or not Class:IsValid() then return false end
        local Skills = Pawn:GetComponentByClass(Class)
        if not Skills or not Skills:IsValid() then return false end
        local Player = Skills.PlayerRef
        if not Player or not Player:IsValid() or Player:GetAddress() ~= Pawn:GetAddress() then return false end
        local SkillType = tonumber(Skills.CurrentSkillEnum)
        if not SkillType or SkillType < 0 or SkillType >= 7 then return false end
        local Current = Skills.CurrentSkillRef
        if not Current or not Current:IsValid() then return false end
        local Refreshed = false
        local WorldAddress = World:GetAddress()
        local Panels = OnlyPanel and { OnlyPanel } or FindUGCHUDPanels(World, "PanelHudSkill", function(HUD)
            return HUD.PanelSkill
        end)
        for _, Panel in ipairs(Panels) do
            if Panel:IsValid() then
                local PanelWorld = Panel:GetWorld()
                if PanelWorld and PanelWorld:IsValid() and PanelWorld:GetAddress() == WorldAddress
                    and Panel.ImgIcon and Panel.ImgIcon:IsValid()
                    and Panel.TxtName and Panel.TxtName:IsValid() and Panel.List and #Panel.List == 4 then
                    Panel:Change(SkillType)
                    ApplySkillHUDSelection(Panel, SkillType, true)
                    if IsGRSkillHUDPanel(Panel) then
                        local PawnAddress = Pawn:GetAddress()
                        PollOnGameThread(function()
                            local ActiveWorld = GetWorld(UEHelpers.GetGameInstance())
                            if not IsMapUGC(ActiveWorld) or ActiveWorld:GetAddress() ~= WorldAddress
                                or not Panel:IsValid() or not Skills:IsValid() or Skills.CurrentSkillEnum ~= SkillType then
                                return true
                            end
                            local ActiveController = GetPlayerControllerForWorld(ActiveWorld)
                            local ActivePawn = ActiveController and ActiveController.Pawn
                            if ActivePawn and ActivePawn:IsValid() and ActivePawn:GetAddress() == PawnAddress
                                and Panel.List and #Panel.List == 4 then
                                ApplySkillHUDSelection(Panel, SkillType, false)
                            end
                            return true
                        end, 60)
                    end
                    Refreshed = true
                end
            end
        end
        if Refreshed then LogDebug("Skill HUD synchronized with player: type=" .. SkillType .. "") end
        return Refreshed
    end
    local function SyncSkillHUDNow(World, Panel, Quiet)
        local Ok, Refreshed = pcall(RefreshSkillHUD, World, Panel)
        if not Ok and not Quiet then LogWarn("Skill HUD synchronization failed: " .. tostring(Refreshed)) end
        return Ok and Refreshed
    end
    local function QueueSkillHUDRefresh(World)
        if SyncSkillHUDNow(World, nil, true) then return end
        local Attempts = 0
        PollOnGameThread(function()
            local CurrentWorld = GetWorld(UEHelpers.GetGameInstance())
            if not IsMapUGC(World) or not CurrentWorld or CurrentWorld:GetAddress() ~= World:GetAddress() then
                return true
            end
            Attempts = Attempts + 1
            if SyncSkillHUDNow(World, nil, true) then
                return true
            end
            if Attempts >= 20 then
                LogWarn("Skill HUD was not ready for synchronization in Map_UGC")
                return true
            end
            return false
        end, 100)
    end
    local function OnHUDShown(Context)
        local HUD = Context:get()
        local Class = StaticFindObject("/Script/Ghostrunner.PanelHUD")
        if not HUD or not HUD:IsValid() or not Class or not HUD:IsA(Class) then return end
        local World = HUD:GetWorld()
        if World and World:IsValid() and IsMapUGC(World) then
            SyncSkillHUDNow(World, HUD.PanelSkill)
            BossUI.SyncOnShow(World, HUD.PanelBoss)
        end
    end
    local function OnHUDSubPanelShown(Context)
        local Panel = Context:get()
        if not Panel or not Panel:IsValid() then return end
        local Class = StaticFindObject("/Script/Ghostrunner.PanelHudSkill")
        local IsSkill = (Class and Class:IsValid() and Panel:IsA(Class)) or IsGRSkillHUDPanel(Panel)
        local BossClass = StaticFindObject("/Script/Ghostrunner.PanelHudBoss")
        local IsBoss = BossClass and BossClass:IsValid() and Panel:IsA(BossClass)
        if not IsSkill and not IsBoss then return end
        local World = Panel:GetWorld()
        if not IsMapUGC(World) then return end
        if IsSkill then
            SyncSkillHUDNow(World, Panel)
        else
            BossUI.SyncOnShow(World, Panel)
        end
    end
    local function Init(OnPanelShownPost)
        for _, Hook in ipairs({
            { "/Script/Ghostrunner.PanelBase:OnShowPanel", OnHUDShown, OnPanelShownPost or function() end },
            { "/Script/Ghostrunner.PanelHudSubBase:Show", OnHUDSubPanelShown, function() end },
        }) do
            local Ok, Error = pcall(RegisterHook, Hook[1], Hook[2], Hook[3])
            if not Ok then LogWarn("Could not register immediate skill HUD synchronization: " .. tostring(Error)) end
        end
    end
    M.Hud.Init = Init
    M.Hud.QueueDashHUDRefresh = QueueDashHUDRefresh
    M.Hud.QueueSkillHUDRefresh = QueueSkillHUDRefresh
    M.Hud.SyncSkillHUDNow = SyncSkillHUDNow
    M.Hud.OnHUDShown = OnHUDShown
    M.Hud.OnHUDSubPanelShown = OnHUDSubPanelShown
end


-- 设置 UGC 关卡内结算界面的各种信息、隐藏 Continue 按钮（构式的幽灵行者，新旧版的用户控件路径不一样😡）
do
    local UEHelpers = require("UEHelpers")
    local Util = M.Util
    local Runtime = M.Runtime
    local WorldAPI = M.World
    local JsonFiles = M.JsonFiles
    local Log = Util.Log
    local LogDebug = Util.LogDebug
    local LogWarn = Util.LogWarn
    local LogError = Util.LogError
    local AsString = Util.AsString
    local ReadJsonFile = JsonFiles.ReadJsonFile
    local GetWorld = WorldAPI.GetWorld
    local IsMapUGC = WorldAPI.IsMapUGC
    local PollOnGameThread = WorldAPI.PollOnGameThread
    local SummaryAPI = M.Summary
    local SUMMARY_PANEL_CLASSES = {
        {
            Class = "/Game/Blueprints/UI/HUD/GR/Summary/BP_PanelSummary.BP_PanelSummary_C",
            Asset = "/Game/Blueprints/UI/HUD/GR/Summary/BP_PanelSummary",
        },
        {
            Class = "/Game/Blueprints/UI/HUD/Summary/BP_PanelSummary.BP_PanelSummary_C",
            Asset = "/Game/Blueprints/UI/HUD/Summary/BP_PanelSummary",
        },
    }
    local PROMPTS_PANEL_CLASS = "/Game/Blueprints/UI/Overlay/Prompts/BP_PanelPrompts.BP_PanelPrompts_C"
    local PROMPTS_PANEL_ASSET = "/Game/Blueprints/UI/Overlay/Prompts/BP_PanelPrompts"
    local PROMPTS_REFRESH_HOOK = PROMPTS_PANEL_CLASS .. ":RefreshBP"
    local PROMPTS_BUTTON_CLASS = "BP_PanelPromptsButton_C"
    local SummaryPanelHooked = false
    local SummaryPanelHideHooked = false
    local PromptsRefreshHooked = false
    local SummaryPanelHooksByPath = {}
    local SummaryPanelHideHooksByPath = {}
    local SummaryAssetsRequested = {}
    local ActiveSummaryWorldAddress = nil
    local SummaryVisibilityGeneration = 0
    local function PromptWidgetText(Widget)
        local ValidOk, IsValid = pcall(function() return Widget and Widget:IsValid() end)
        if not ValidOk or not IsValid then return "" end
        local Ok, Value = pcall(function() return Widget:GetText():ToString() end)
        return Ok and type(Value) == "string" and Value or ""
    end
    local function HideSummaryContinuePrompt(World, Quiet)
        if not World or not World:IsValid() then return false end
        local WorldAddress = World:GetAddress()
        local Buttons = FindAllOf(PROMPTS_BUTTON_CLASS) or {}
        local Hidden, Seen = 0, {}
        for _, Button in ipairs(Buttons) do
            local ValidOk, IsValid = pcall(function() return Button and Button:IsValid() end)
            if ValidOk and IsValid then
                local WorldOk, ButtonWorld = pcall(function() return Button:GetWorld() end)
                local ButtonWorldOk, ButtonWorldValid = pcall(function() return ButtonWorld and ButtonWorld:IsValid() end)
                if WorldOk and ButtonWorldOk and ButtonWorldValid
                    and ButtonWorld:GetAddress() == WorldAddress then
                    local PromptText = table.concat({
                        PromptWidgetText(Button.TxtPrompt),
                        PromptWidgetText(Button.RtxtPrompt),
                    }, " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
                    local Name = Button:GetFName():ToString()
                    local Search = PromptText:lower()
                    local IsContinue = Name == "Prompt_2" or Search:find("continue", 1, true) ~= nil
                    Seen[#Seen + 1] = Name .. "[" .. PromptText .. "]"
                    if IsContinue then
                        local HideOk = pcall(function()
                            Button:SetVisibility(1)
                        end)
                        if HideOk then
                            Hidden = Hidden + 1
                            if not Quiet then
                                LogDebug("Hidden Continue prompt component " .. Name .. " (" .. PromptText .. ")")
                            end
                        end
                    end
                end
            end
        end
        if Hidden == 0 and not Quiet then
            LogWarn("Continue prompt was not found. Summary prompt items: "
                .. (#Seen > 0 and table.concat(Seen, ", ") or "none") .. "")
        end
        return Hidden > 0
    end
    local CurrentRunStats = { WorldAddress = nil, TimeSeconds = nil, DeathCount = nil }
    local PanelStatsTimeHooked = false
    local PanelStatsDeathsHooked = false
    local function RecordNativePanelStat(Context, ValueParam, Field)
        local Panel = Context:get()
        if not Panel or not Panel:IsValid() then return end
        local World = Panel:GetWorld()
        if not World or not World:IsValid() or not IsMapUGC(World) then return end
        local Value = tonumber(AsString(ValueParam))
        if Value == nil then return end
        local Address = World:GetAddress()
        if CurrentRunStats.WorldAddress ~= Address then
            CurrentRunStats = { WorldAddress = Address, TimeSeconds = nil, DeathCount = nil }
        end
        if CurrentRunStats[Field] == nil then
            LogDebug("Captured native PanelStatistics " .. Field .. " value: " .. tostring(Value) .. "")
        end
        CurrentRunStats[Field] = Value
    end
    local function OnNativePanelTimeUpdated(Context, InTime)
        RecordNativePanelStat(Context, InTime, "TimeSeconds")
    end
    local function OnNativePanelDeathsUpdated(Context, InCount)
        RecordNativePanelStat(Context, InCount, "DeathCount")
    end
    local function GetLevelManagerTime(World)
        local Address = World:GetAddress()
        for _, Manager in ipairs(FindAllOf("LevelManager") or {}) do
            local ManagerValidOk, ManagerValid = pcall(function() return Manager and Manager:IsValid() end)
            if ManagerValidOk and ManagerValid then
                local WorldOk, ManagerWorld = pcall(function() return Manager:GetWorld() end)
                local ManagerWorldOk, ManagerWorldValid = pcall(function()
                    return ManagerWorld and ManagerWorld:IsValid()
                end)
                if WorldOk and ManagerWorldOk and ManagerWorldValid
                    and ManagerWorld:GetAddress() == Address then
                    local TimeOk, Value = pcall(function() return Manager:GetTime() end)
                    local Seconds = TimeOk and (tonumber(Value) or tonumber(AsString(Value))) or nil
                    if Seconds ~= nil then return Seconds end
                end
            end
        end
        return nil
    end
    local function ReadPanelStatisticsText(World)
        local Address = World:GetAddress()
        for _, Stats in ipairs(FindAllOf("PanelStatistics") or {}) do
            local StatsValidOk, StatsValid = pcall(function() return Stats and Stats:IsValid() end)
            if StatsValidOk and StatsValid then
                local WorldOk, StatsWorld = pcall(function() return Stats:GetWorld() end)
                local StatsWorldOk, StatsWorldValid = pcall(function() return StatsWorld and StatsWorld:IsValid() end)
                if WorldOk and StatsWorldOk and StatsWorldValid and StatsWorld:GetAddress() == Address then
                    local function ReadLabel(Label)
                        local ValidOk, IsValid = pcall(function() return Label and Label:IsValid() end)
                        if not ValidOk or not IsValid then return nil end
                        local TextOk, FText = pcall(function() return Label:GetText() end)
                        if not TextOk or FText == nil then return nil end
                        return AsString(FText)
                    end
                    local TimeString = ReadLabel(Stats.TxtTime)
                    local DeathsString = ReadLabel(Stats.TxtDeaths)
                    if (TimeString and TimeString ~= "" and TimeString ~= "--")
                        or (DeathsString and DeathsString ~= "" and DeathsString ~= "--") then
                        return TimeString, DeathsString
                    end
                end
            end
        end
        return nil, nil
    end
    local function FormatTimeFallback(Seconds)
        if Seconds < 0 then return "--" end
        local Centiseconds = math.floor(Seconds * 100)
        local Hours = math.floor(Centiseconds / 360000)
        local Minutes = math.floor(Centiseconds / 6000) % 60
        local WholeSeconds = math.floor(Centiseconds / 100) % 60
        local Fraction = Centiseconds % 100
        if Hours > 0 then
            return string.format("%d:%02d:%02d.%02d", Hours, Minutes, WholeSeconds, Fraction)
        end
        return string.format("%02d:%02d.%02d", math.floor(Centiseconds / 6000), WholeSeconds, Fraction)
    end
    local function SetOriginalSummaryStats(Panel, World)
        local TimeValue, DeathValue = ReadPanelStatisticsText(World)
        local StatsAddress = World:GetAddress()
        local CachedTime = CurrentRunStats.WorldAddress == StatsAddress and CurrentRunStats.TimeSeconds or nil
        local CachedDeaths = CurrentRunStats.WorldAddress == StatsAddress and CurrentRunStats.DeathCount or nil
        local CurrentTime = CachedTime or GetLevelManagerTime(World)
        local CurrentDeaths = CachedDeaths
        if CurrentTime ~= nil then
            Panel.CurTime = math.floor(CurrentTime * 100)
            if not TimeValue or TimeValue == "" or TimeValue == "--" then
                TimeValue = FormatTimeFallback(CurrentTime)
            end
        end
        if CurrentDeaths ~= nil then
            Panel.CurDeaths = math.floor(CurrentDeaths)
            if not DeathValue or DeathValue == "" or DeathValue == "--" then
                DeathValue = tostring(math.floor(CurrentDeaths))
            end
        end
        local TextLibrary = StaticFindObject("/Script/Engine.Default__KismetTextLibrary")
        if not TextLibrary or not TextLibrary:IsValid() then
            LogWarn("Cannot format original summary stats: KismetTextLibrary is unavailable")
            return false
        end
        local Updated = false
        local TimeElement, DeathsElement = Panel.TimeLocal, Panel.DeathsLocal
        if TimeElement and TimeElement:IsValid() and TimeValue and TimeValue ~= "" and TimeValue ~= "--" then
            local Ok = pcall(function() TimeElement:SetValue(TextLibrary:Conv_StringToText(TimeValue)) end)
            Updated = Updated or Ok
        end
        if DeathsElement and DeathsElement:IsValid() and DeathValue and DeathValue ~= "" and DeathValue ~= "--" then
            local Ok = pcall(function() DeathsElement:SetValue(TextLibrary:Conv_StringToText(DeathValue)) end)
            Updated = Updated or Ok
        end
        Log("Native summary values: time=" .. tostring(CurrentTime or TimeValue)
            .. " deaths=" .. tostring(CurrentDeaths or DeathValue) .. "")
        return Updated
    end
    local function KeepSummaryContinueHidden(World)
        SummaryVisibilityGeneration = SummaryVisibilityGeneration + 1
        local Generation = SummaryVisibilityGeneration
        local WorldAddress = World:GetAddress()
        PollOnGameThread(function()
            if Generation ~= SummaryVisibilityGeneration or ActiveSummaryWorldAddress ~= WorldAddress
                or not World:IsValid() then return true end
            local CurrentWorld = GetWorld(UEHelpers.GetGameInstance())
            if not CurrentWorld or not CurrentWorld:IsValid() or not IsMapUGC(CurrentWorld)
                or CurrentWorld:GetAddress() ~= WorldAddress then return true end
            HideSummaryContinuePrompt(World, true)
            return false
        end, 100)
    end
    local function OnSummaryPanelShown(Context)
        local Panel = Context:get()
        if not Panel or not Panel:IsValid() then return end
        local ClassOk, ClassName = pcall(function() return Panel:GetClass():GetFullName() end)
        if not ClassOk or not ClassName or not ClassName:find("BP_PanelSummary_C", 1, true) then return end
        local World = Panel:GetWorld()
        if not World or not World:IsValid() or not IsMapUGC(World) then return end
        ActiveSummaryWorldAddress = World:GetAddress()
        if not Runtime.LastMapImportPath or not Runtime.LastMapImportWorld or not Runtime.LastMapImportWorld:IsValid()
            or Runtime.LastMapImportWorld:GetAddress() ~= World:GetAddress() then
            LogWarn("Summary panel shown without a matching UGC JSON path; kept the game-provided title")
        else
            local Data, ReadError = ReadJsonFile(Runtime.LastMapImportPath)
            if type(Data) ~= "table" then
                LogWarn("Could not read UGC projectName for the summary title: " .. tostring(ReadError))
            else
                local ProjectName = Data.projectName
                if ProjectName ~= nil and type(ProjectName) ~= "string" then ProjectName = tostring(ProjectName) end
                local Title = Panel.TxtTitle
                local TextLibrary = StaticFindObject("/Script/Engine.Default__KismetTextLibrary")
                if ProjectName and ProjectName ~= "" and Title and Title:IsValid()
                    and TextLibrary and TextLibrary:IsValid() then
                    Title:SetText(TextLibrary:Conv_StringToText(ProjectName))
                    Log("Summary title set from JSON projectName: " .. ProjectName)
                end
            end
        end
        SetOriginalSummaryStats(Panel, World)
        HideSummaryContinuePrompt(World)
        KeepSummaryContinueHidden(World)
    end
    local function OnSummaryPanelHidden(Context)
        local Panel = Context:get()
        if not Panel or not Panel:IsValid() then return end
        local ClassOk, ClassName = pcall(function() return Panel:GetClass():GetFullName() end)
        if not ClassOk or not ClassName or not ClassName:find("BP_PanelSummary_C", 1, true) then return end
        ActiveSummaryWorldAddress = nil
    end
    local function OnSummaryPromptsRefreshed(Context)
        if not ActiveSummaryWorldAddress then return end
        local Prompts = Context:get()
        if not Prompts or not Prompts:IsValid() then return end
        local World = Prompts:GetWorld()
        if not World or not World:IsValid() or not IsMapUGC(World)
            or World:GetAddress() ~= ActiveSummaryWorldAddress then return end
        HideSummaryContinuePrompt(World)
    end
    local function OnPanelBaseShownPost(Context)
        local Panel = Context:get()
        if not Panel or not Panel:IsValid() then return end
        local ClassName = Panel:GetClass():GetFullName()
        if ClassName:find("BP_PanelSummary_C", 1, true) then
            if OnSummaryPanelShown then OnSummaryPanelShown(Context) end
        elseif ClassName:find("BP_PanelPrompts_C", 1, true) then
            if OnSummaryPromptsRefreshed then OnSummaryPromptsRefreshed(Context) end
        end
    end
    local function TryRegisterNativePanelStatsHooks()
        local Class = StaticFindObject("/Script/Ghostrunner.PanelStatistics")
        if not Class or not Class:IsValid() then return end
        if not PanelStatsTimeHooked then
            local Ok, PreHook, PostHook = pcall(RegisterHook,
                "/Script/Ghostrunner.PanelStatistics:UpdateTime", OnNativePanelTimeUpdated, function() end)
            PanelStatsTimeHooked = Ok and (PreHook ~= nil or PostHook ~= nil)
            if PanelStatsTimeHooked then LogDebug("Hooked native PanelStatistics:UpdateTime") end
        end
        if not PanelStatsDeathsHooked then
            local Ok, PreHook, PostHook = pcall(RegisterHook,
                "/Script/Ghostrunner.PanelStatistics:UpdateDeaths", OnNativePanelDeathsUpdated, function() end)
            PanelStatsDeathsHooked = Ok and (PreHook ~= nil or PostHook ~= nil)
            if PanelStatsDeathsHooked then LogDebug("Hooked native PanelStatistics:UpdateDeaths") end
        end
    end
    local PromptsHookLoadRequested = false
    function SummaryAPI.Init()
        PollOnGameThread(function()
            TryRegisterNativePanelStatsHooks()
            for _, SummaryInfo in ipairs(SUMMARY_PANEL_CLASSES) do
                local ClassOk, SummaryClass = pcall(StaticFindObject, SummaryInfo.Class)
                if ClassOk and SummaryClass and SummaryClass:IsValid() then
                    if not SummaryPanelHooksByPath[SummaryInfo.Class] then
                        local HookOk, PreHook, PostHook = pcall(RegisterHook,
                            SummaryInfo.Class .. ":OnShowPanel", OnSummaryPanelShown, function() end)
                        if HookOk and (PreHook ~= nil or PostHook ~= nil) then
                            SummaryPanelHooksByPath[SummaryInfo.Class] = true
                            SummaryPanelHooked = true
                            LogDebug("Hooked summary panel: " .. SummaryInfo.Class .. ":OnShowPanel")
                        end
                    end
                    if not SummaryPanelHideHooksByPath[SummaryInfo.Class] then
                        local HookOk, PreHook, PostHook = pcall(RegisterHook,
                            SummaryInfo.Class .. ":OnHidePanel", OnSummaryPanelHidden, function() end)
                        if HookOk and (PreHook ~= nil or PostHook ~= nil) then
                            SummaryPanelHideHooksByPath[SummaryInfo.Class] = true
                            SummaryPanelHideHooked = true
                            LogDebug("Hooked summary hide event: " .. SummaryInfo.Class)
                        end
                    end
                elseif not SummaryAssetsRequested[SummaryInfo.Asset] then
                    SummaryAssetsRequested[SummaryInfo.Asset] = true
                    pcall(LoadAsset, SummaryInfo.Asset)
                end
            end
            if SummaryPanelHooked and SummaryPanelHideHooked and PromptsRefreshHooked then return true end
            local PromptsClassOk, PromptsClass = pcall(StaticFindObject, PROMPTS_PANEL_CLASS)
            if PromptsClassOk and PromptsClass and PromptsClass:IsValid() then
                if not PromptsRefreshHooked then
                    local HookOk, PreHook, PostHook = pcall(RegisterHook, PROMPTS_REFRESH_HOOK,
                        OnSummaryPromptsRefreshed, function() end)
                    if HookOk and (PreHook ~= nil or PostHook ~= nil) then
                        PromptsRefreshHooked = true
                        LogDebug("Hooked BP_PanelPrompts_C:RefreshBP")
                    end
                end
            elseif not PromptsHookLoadRequested then
                PromptsHookLoadRequested = true
                pcall(LoadAsset, PROMPTS_PANEL_ASSET)
            end
            return SummaryPanelHooked and SummaryPanelHideHooked and PromptsRefreshHooked
        end, 1000)
    end
    function SummaryAPI.ResetRunStats(WorldAddress)
        CurrentRunStats = { WorldAddress = WorldAddress, TimeSeconds = nil, DeathCount = nil }
    end
    SummaryAPI.OnPanelBaseShownPost = OnPanelBaseShownPost
end


-- 进入 UGC 关卡并进行初始化
do
    local UEHelpers = require("UEHelpers")
    local Config = M.Config
    local Util = M.Util
    local Runtime = M.Runtime
    local WorldAPI = M.World
    local JsonFiles = M.JsonFiles
    local ActorRegistry = M.ActorRegistry
    local SceneImporter = M.Scene
    local AssetsAPI = M.Assets
    local HelAPI = M.Hel
    local BossUI = M.BossUI
    local SummaryAPI = M.Summary
    local HudAPI = M.Hud
    local Log = Util.Log
    local LogDebug = Util.LogDebug
    local LogWarn = Util.LogWarn
    local LogError = Util.LogError
    local AsString = Util.AsString
    local ReadVector = Util.ReadVector
    local ReadRotator = Util.ReadRotator
    local SpawnAt = AssetsAPI.SpawnAt
    local PollOnGameThread = WorldAPI.PollOnGameThread
    local GetWorld = WorldAPI.GetWorld
    local IsMapUGC = WorldAPI.IsMapUGC
    local GetPlayerControllerForWorld = WorldAPI.GetPlayerControllerForWorld
    local FindPlayerStart = WorldAPI.FindPlayerStart
    local SetPlayerToPlayerStart = WorldAPI.SetPlayerToPlayerStart
    local EffectiveSelf = ActorRegistry.EffectiveSelf
    local GetModActorForWorld = ActorRegistry.GetForWorld
    local ResolveAgainstJsonFolder = JsonFiles.ResolveAgainstJsonFolder
    local MapFlow = M.MapFlow
    local MapImportPending = nil
    local MapImportRunning = false
    local RestartHookReady = false
    local CleanupMessagePanelsAfterUGC = false
    local function UnbindDetachedMessagePanels(World)
        local DetachedPanels = {}
        local HasActivePanel = false
        for _, Panel in ipairs(FindAllOf("PanelMessage") or {}) do
            local Title = Panel:IsValid() and Panel.RtxtTitle
            if Title and Title:IsValid() and not Panel:GetFullName():find("Default__", 1, true) then
                local Parent = Panel:GetParent()
                if Panel:IsInViewport() or (Parent and Parent:IsValid()) then
                    local PanelWorld = Panel:GetWorld()
                    HasActivePanel = HasActivePanel or (PanelWorld and PanelWorld:IsValid()
                        and PanelWorld:GetAddress() == World:GetAddress())
                else
                    DetachedPanels[#DetachedPanels + 1] = Panel
                end
            end
        end
        if #DetachedPanels == 0 then return true end
        if not HasActivePanel then return false end
        local Bridge = GetModActorForWorld(World)
        local Unbind = Bridge and Bridge.UnbindDetachedMessagePanel
        if not Unbind or not Unbind:IsValid() then return false end
        local EventSources = FindAllOf("MessageEvents") or {}
        local Removed = false
        for _, Events in ipairs(EventSources) do
            if Events:IsValid() and not Events:GetFullName():find("Default__", 1, true) then
                for _, Panel in ipairs(DetachedPanels) do
                    Bridge:UnbindDetachedMessagePanel(Events, Panel)
                end
                Removed = true
            end
        end
        if Removed then
            LogDebug("Unbound previous map's detached confirmation panel(s): " .. #DetachedPanels .. "")
        end
        return Removed
    end
    local function PrepareConfirmationPanel(World)
        local Attempts = 0
        local function Check()
            local CurrentWorld = GetWorld(UEHelpers.GetGameInstance())
            if not CurrentWorld or not CurrentWorld:IsValid() or not World:IsValid()
                or CurrentWorld:GetAddress() ~= World:GetAddress() then
                return true
            end
            local Ok, Ready = pcall(UnbindDetachedMessagePanels, World)
            if Ok and Ready then return true end
            Attempts = Attempts + 1
            if Attempts >= 10 then
                LogWarn("Could not clean detached confirmation panels: " ..
                    (Ok and "the replacement panel or ModActor binding was unavailable" or tostring(Ready)))
                return true
            end
            return false
        end
        if not Check() then PollOnGameThread(Check) end
    end
    function MapFlow.Init()
        RegisterLoadMapPostHook(function(_, WorldParam)
            if not CleanupMessagePanelsAfterUGC then return end
            local World = WorldParam:get()
            if not World or not World:IsValid() or IsMapUGC(World) then return end
            CleanupMessagePanelsAfterUGC = false
            PrepareConfirmationPanel(World)
        end)
    end
    local function BindUGCRestart(World)
        if not RestartHookReady then return end
        local Bridge = GetModActorForWorld(World)
        local Setter = Bridge and Bridge.SetUGCMapRestartHandler
        local Manager = UEHelpers.GetGameInstance()
        local Events = FindFirstOf("GameEvents")
        if not Setter or not Setter:IsValid() or not Manager or not Manager:IsValid()
            or not Events or not Events:IsValid() then
            LogWarn("Could not bind confirmed UGC restart: native events or ModActor are unavailable")
            return
        end
        Bridge:SetUGCMapRestartHandler(Events, Manager, true)
    end
    local function InitializeUGCLevel(World)
        for _, LevelManager in ipairs(FindAllOf("LevelManager") or {}) do
            if LevelManager:IsValid() and LevelManager.bIsPersistent then
                local ManagerWorld = LevelManager:GetWorld()
                if ManagerWorld and ManagerWorld:IsValid() and ManagerWorld:GetAddress() == World:GetAddress() then
                    return LevelManager
                end
            end
        end
        for _, Panel in ipairs(FindAllOf("PanelStartMenu") or {}) do
            if Panel:IsValid() then
                Panel:HideInstant()
                LogDebug("Closed the main-menu panel before initializing Map_UGC")
            end
        end
        local LevelManagerClass = StaticFindObject("/Script/Ghostrunner.LevelManager")
        if not LevelManagerClass or not LevelManagerClass:IsValid() then
            LogError("Ghostrunner level manager class is unavailable")
            return
        end
        local LevelManager = SpawnAt(World, LevelManagerClass, ReadVector(), ReadRotator())
        if not LevelManager or not LevelManager.bIsPersistent then
            LogError("Could not create a persistent Ghostrunner level manager")
            return
        end
        Log("Ghostrunner level manager initialized in Map_UGC")
        PrepareConfirmationPanel(World)
        CleanupMessagePanelsAfterUGC = true
        BindUGCRestart(World)
        local Input = StaticFindObject("/Script/Ghostrunner.Default__PlayerInputOML")
        if Input and Input:IsValid() then
            Input:EnableMenu()
            LogDebug("Native pause input enabled in Map_UGC")
        end
        return LevelManager
    end
    local function StartUGCLevelTimer()
        local LevelFlow = StaticFindObject("/Script/Ghostrunner.Default__LevelFlowTrigger")
        if not LevelFlow or not LevelFlow:IsValid() then
            error("LevelFlowTrigger is unavailable")
        end
        LevelFlow:UpdateLevelFlow(0, 1)
        Log("UGC level timer started after scene import")
    end
    local function UseClassicDifficultyForUGC()
        local Manager = UEHelpers.GetGameInstance()
        if Manager and Manager:IsValid() then
            local SetterOk, Setter = pcall(function() return Manager.SetModeType end)
            local ValidOk, SetterValid = pcall(function() return SetterOk and Setter and Setter:IsValid() end)
            if ValidOk and SetterValid then
                local SetOk, SetError = pcall(function() Manager:SetModeType(0, false) end)
                if SetOk then
                    local Database = Manager.HardModeDatabase
                    if Database and Database:IsValid() then Database.bIsHardMode = false end
                    local HardOk, IsHard = pcall(function() return Manager:GetIsHardMode() end)
                    if not HardOk or IsHard then
                        local NormalOk, IsNormal = pcall(function() return Manager:GetIsNormalMode() end)
                        if NormalOk and IsNormal then IsHard = false end
                    end
                    LogDebug("UGC difficulty handoff: default-build mode type=0, hard mode=" .. tostring(IsHard) .. "")
                    return
                end
                LogWarn("Could not reset default GameManager mode before UGC: " .. tostring(SetError))
            end
        end
        local Database = Manager and Manager:IsValid() and Manager.HardModeDatabase
        local Before = Database and Database:IsValid() and Database.bIsHardMode
        if Database and Database:IsValid() then
            Database.bIsHardMode = false
        end
        if Manager and Manager:IsValid() then
            local Ok, IsHard = pcall(function() return Manager:GetIsHardMode() end)
            if Ok then LogDebug("UGC difficulty handoff: save difficulty was=" .. tostring(Before)
                .. ", runtime hard mode=" .. tostring(IsHard) .. "") end
        end
    end
    local function RunImportInMap(World, JsonPath)
        if MapImportRunning then
            LogWarn("Map import already running; ignoring duplicate request")
            return
        end
        SummaryAPI.ResetRunStats(World:GetAddress())
        MapImportRunning = true
        local ImportInputController = nil
        local ImportInputLocked = false
        local function LockImportInput(Controller)
            if ImportInputLocked or not Controller or not Controller:IsValid() then return end
            local MoveOk = pcall(function() Controller:SetIgnoreMoveInput(true) end)
            local LookOk = pcall(function() Controller:SetIgnoreLookInput(true) end)
            if MoveOk or LookOk then
                ImportInputController = Controller
                ImportInputLocked = true
                LogDebug("Locked player movement while importing UGC assets")
            end
        end
        local function ReleaseImportInput()
            if not ImportInputLocked then return end
            local Controller = ImportInputController
            ImportInputController = nil
            ImportInputLocked = false
            if Controller and Controller:IsValid() then
                pcall(function() Controller:SetIgnoreMoveInput(false) end)
                pcall(function() Controller:SetIgnoreLookInput(false) end)
                LogDebug("Released player movement after UGC import")
            end
        end
        local WaitTicks = 0
        local function TryImport()
            if not World or not World:IsValid() then
                LogError("Map_UGC world became invalid during import")
                ReleaseImportInput()
                MapImportRunning = false
                return true
            end
            local PC = GetPlayerControllerForWorld(World)
            LockImportInput(PC)
            local Pawn = PC and PC.Pawn
            local Ready = PC and PC:IsValid() and Pawn and Pawn:IsValid()
            if not Ready then
                WaitTicks = WaitTicks + 1
                if WaitTicks < 20 then
                    return false
                end
                LogWarn("Pawn not ready; importing without moving the player")
            else
                LogDebug("Player pawn: " .. Pawn:GetClass():GetFullName())
            end
            UseClassicDifficultyForUGC()
            local PlayerStart, ImportFinished, HasHel = SceneImporter.Import(nil, JsonPath, World)
            if HasHel then
                local Ok, Error = pcall(HelAPI.Preload, World)
                if not Ok then LogWarn("Could not prepare Hel's execution: " .. tostring(Error)) end
            end
            PlayerStart = PlayerStart or FindPlayerStart(World)
            if PlayerStart then
                SetPlayerToPlayerStart(World, PlayerStart)
            else
                LogWarn("No PlayerStart found after import; player was not moved")
            end
            local Initialized, LevelManager = pcall(InitializeUGCLevel, World)
            if not Initialized then
                LogError("Ghostrunner level manager initialization failed: " .. tostring(LevelManager))
            else
                if ImportFinished and LevelManager then
                    local TimerStarted, TimerError = pcall(StartUGCLevelTimer)
                    if not TimerStarted then
                        LogWarn("Could not start UGC level timer: " .. tostring(TimerError))
                    end
                end
                HudAPI.QueueDashHUDRefresh(World)
                HudAPI.QueueSkillHUDRefresh(World)
            end
            Runtime.LastMapImportPath = JsonPath
            Runtime.LastMapImportWorld = World
            Runtime.LastMapImportTime = os.time()
            MapImportRunning = false
            UseClassicDifficultyForUGC()
            BossUI.PrepareForMapImport(World)
            ReleaseImportInput()
            return true
        end
        PollOnGameThread(function()
            local Ok, Done = pcall(TryImport)
            if not Ok then
                ReleaseImportInput()
                MapImportRunning = false
                LogError("Map import failed: " .. tostring(Done))
                return true
            end
            return Done
        end)
    end
    local function GetCampaignSave(World)
        local Library = StaticFindObject("/Script/Engine.Default__SubsystemBlueprintLibrary")
        local ManagerClass = StaticFindObject("/Script/Ghostrunner.SaveGameManager")
        if not Library or not Library:IsValid() or not ManagerClass or not ManagerClass:IsValid() then
            return nil
        end
        local Manager = Library:GetGameInstanceSubsystem(World, ManagerClass)
        if not Manager or not Manager:IsValid() then
            return nil
        end
        local Save = Manager:GetSave()
        if not Save or not Save:IsValid() then
            return nil
        end
        return Save
    end
    local function IsCampaignProfileReady(World)
        return GetCampaignSave(World) ~= nil
    end
    local function OpenOrImportMap(World, JsonPath, ReloadCurrent)
        if IsMapUGC(World) and not ReloadCurrent then
            RunImportInMap(World, JsonPath)
            return
        end
        if MapImportPending then
            LogWarn("Map_UGC is already opening; ignoring duplicate request")
            return
        end
        local Pending = { Path = JsonPath }
        local ReloadWorldAddress = ReloadCurrent and World:GetAddress()
        MapImportPending = Pending
        local TravelRequested = false
        local WaitingForProfile = false
        PollOnGameThread(function()
            if MapImportPending ~= Pending then
                return true
            end
            local CurrentWorld = GetWorld(UEHelpers.GetGameInstance())
            if IsMapUGC(CurrentWorld) and (not ReloadWorldAddress
                or (TravelRequested and CurrentWorld:GetAddress() ~= ReloadWorldAddress)) then
                MapImportPending = nil
                Log("Map_UGC loaded. Starting import")
                RunImportInMap(CurrentWorld, Pending.Path)
                return true
            end
            if TravelRequested or not CurrentWorld or not CurrentWorld:IsValid() then
                return false
            end
            local Ok, Requested = pcall(function()
                if not IsCampaignProfileReady(CurrentWorld) then
                    if not WaitingForProfile then
                        WaitingForProfile = true
                        Log("Waiting for the campaign profile. Finish entering the main menu")
                    end
                    return false
                end
                if ReloadWorldAddress then
                    if CurrentWorld:GetAddress() ~= ReloadWorldAddress then
                        MapImportPending = nil
                        return false
                    end
                    UEHelpers.GetGameInstance():TryUnPause(0)
                    Log("Replaying UGC map: " .. Pending.Path)
                end
                UseClassicDifficultyForUGC()
                Log("Opening map with the campaign character: " .. Config.MAP_UGC_PATH)
                UEHelpers.GetGameplayStatics():OpenLevel(CurrentWorld,
                    UEHelpers.FindOrAddFName(Config.MAP_UGC_PATH), true,
                    "game=/Game/GameModes/BP_GhostrunnerGameMode.BP_GhostrunnerGameMode_C")
                return true
            end)
            if not Ok then
                MapImportPending = nil
                LogError("Cannot open " .. Config.MAP_UGC_PATH .. ": " .. tostring(Requested))
                return true
            end
            TravelRequested = Requested
            return MapImportPending ~= Pending
        end)
        PollOnGameThread(function()
            if MapImportPending == Pending then
                MapImportPending = nil
                if TravelRequested then
                    LogError("Map_UGC did not finish loading within 30 seconds")
                else
                    LogWarn("Campaign profile is unavailable. Finish entering the main menu and retry")
                end
            end
            return true
        end, 30000)
    end
    local function OnImportEvent(Context, JsonPath)
        local Self = EffectiveSelf(Context:get())
        local Path = ResolveAgainstJsonFolder(AsString(JsonPath))
        if not Path then
            LogWarn("WBP_LoadButton did not supply a scene filename")
            return
        end
        Log("WBP_LoadButton selected: " .. Path)
        if MapImportPending or MapImportRunning then
            LogWarn("Import already in progress; ignoring duplicate request")
            return
        end
        local World = GetWorld(Self)
        if not World or not World:IsValid() then
            LogWarn("Cannot import: world is not valid")
            return
        end
        if Runtime.LastMapImportPath == Path and Runtime.LastMapImportWorld == World then
            LogWarn("This JSON was already imported into this world; ignoring duplicate")
            return
        end
        OpenOrImportMap(World, Path)
    end
    local function OnRestartUGCScene(Context)
        Log("UGC restart event received")
        local World = GetWorld(Context:get())
        if not IsMapUGC(World) or MapImportPending or MapImportRunning then return end
        if not Runtime.LastMapImportPath or not Runtime.LastMapImportWorld or not Runtime.LastMapImportWorld:IsValid()
            or Runtime.LastMapImportWorld:GetAddress() ~= World:GetAddress() then
            LogWarn("Cannot restart UGC map: no scene has been loaded in this world")
            return
        end
        OpenOrImportMap(World, Runtime.LastMapImportPath, true)
    end
    function MapFlow.SetRestartHookReady(Ready)
        RestartHookReady = Ready
    end
    MapFlow.OnImportEvent = OnImportEvent
    MapFlow.OnRestartUGCScene = OnRestartUGCScene
end


-- ModActor 的绑定和自定义事件注册
do
    local UEHelpers = require("UEHelpers")
    local Config = M.Config
    local Runtime = M.Runtime
    local Util = M.Util
    local WorldAPI = M.World
    local AssetsAPI = M.Assets
    local SceneIO = M.SceneIO
    local BossUI = M.BossUI
    local BossFight = M.BossFight
    local MapFlow = M.MapFlow
    local Log = Util.Log
    local LogDebug = Util.LogDebug
    local LogWarn = Util.LogWarn
    local LogError = Util.LogError
    local PollOnGameThread = WorldAPI.PollOnGameThread
    local GetWorld = WorldAPI.GetWorld
    local ModActorEvents = M.ModActorEvents
    local HooksRegistered = false
    local RestartHookRegistered = false
    local ImportHooked = false
    local BossAIHooked = false
    local MetadataHooked = false
    local ListHooked = false
    local function RegisterModHooks(Actor)
        if not Actor then
            local FoundOk, Found = pcall(FindFirstOf, "ModActor_C")
            local ValidOk, Valid = pcall(function() return Found and Found:IsValid() end)
            if FoundOk and ValidOk and Valid then
                Actor = Found
                if Runtime.ModActor ~= Actor then AssetsAPI.ResetObjectCache() end
                Runtime.ModActor = Actor
                LogDebug("Bound ModActor from the game-thread hook registration")
            end
        end
        if Actor then
            BossUI.ResetIfOutsideUGC(Actor)
        end
        if HooksRegistered then
            return
        end
        local ImportError = nil
        local MetadataError = nil
        local ListError = nil
        if not ImportHooked then
            local OkImport, ImportPre, ImportPost = pcall(RegisterHook,
                Config.MOD_ACTOR_CLASS .. ":" .. Config.EVENT_IMPORT, MapFlow.OnImportEvent)
            if OkImport and (ImportPre ~= nil or ImportPost ~= nil) then
                ImportHooked = true
            else
                ImportError = ImportPre
            end
        end
        if not MetadataHooked then
            local OkMetadata, MetadataPre, MetadataPost = pcall(RegisterHook,
                Config.MOD_ACTOR_CLASS .. ":" .. Config.EVENT_GET_METADATA, SceneIO.OnGetMetadataEvent)
            if OkMetadata and (MetadataPre ~= nil or MetadataPost ~= nil) then
                MetadataHooked = true
            else
                MetadataError = MetadataPre
            end
        end
        if not ListHooked then
            local OkList, ListPre, ListPost = pcall(RegisterHook,
                Config.MOD_ACTOR_CLASS .. ":" .. Config.EVENT_LIST_FILES, SceneIO.OnListFilesEvent)
            if OkList and (ListPre ~= nil or ListPost ~= nil) then
                ListHooked = true
            else
                ListError = ListPre
            end
        end
        if not RestartHookRegistered then
            local Ok, HookId = pcall(RegisterHook, Config.MOD_ACTOR_CLASS .. ":LuaRestartUGCScene", MapFlow.OnRestartUGCScene)
            RestartHookRegistered = Ok and HookId ~= nil
            MapFlow.SetRestartHookReady(RestartHookRegistered)
            if not RestartHookRegistered then LogWarn("Could not register the UGC restart event: " .. tostring(HookId)) end
        end
        if not BossAIHooked then
            local FunctionPath = Config.MOD_ACTOR_CLASS .. ":" .. Config.EVENT_SET_BOSS_AI
            local Event = StaticFindObject(FunctionPath)
            if Event and Event:IsValid() then
                local Ok, Pre, Post = pcall(RegisterHook, FunctionPath, BossFight.OnSetBossAIEvent)
                BossAIHooked = Ok and (Pre ~= nil or Post ~= nil)
            end
        end
        if ImportHooked and MetadataHooked then
            HooksRegistered = true
            Log("Hooks registered on " .. Config.MOD_ACTOR_CLASS)
            if not ListHooked then
                LogWarn("Optional file-list hook missing. Add Custom Event " .. Config.EVENT_LIST_FILES .. "()")
            end
        else
            LogError("Hook registration failed. Create ModActor custom events:")
            LogError("  " .. Config.EVENT_IMPORT .. "(JsonPath: string)")
            LogError("  " .. Config.EVENT_GET_METADATA .. "(JsonPath: string)")
            LogError("  " .. Config.EVENT_SET_METADATA .. "(ProjectName, Author, Version: string)")
            LogError("  " .. Config.EVENT_LIST_FILES .. "()")
            LogError("  " .. Config.EVENT_CLEAR_FILES .. "()")
            LogError("  " .. Config.EVENT_ADD_FILE .. "(FileName: string)")
            LogError("  " .. Config.EVENT_SET_BOSS_AI .. "(BossActor: object)")
            if not ImportHooked then
                LogError("  Import hook: " .. tostring(ImportError))
            end
            if not MetadataHooked then
                LogError("  Metadata hook: " .. tostring(MetadataError))
            end
            if not ListHooked then
                LogError("  List hook: " .. tostring(ListError))
            end
        end
    end
    function ModActorEvents.Start()
        ExecuteInGameThread(function()
            pcall(function()
                local Actor = FindFirstOf("ModActor_C")
                if Actor and Actor:IsValid() then
                    Runtime.ModActor = Actor
                    RegisterModHooks(Actor)
                end
            end)
        end)
        local PollTicks = 0
        local ClassAttempted = false
        local ClassLoadTried = false
        PollOnGameThread(function()
            local CurrentWorld = GetWorld(UEHelpers.GetGameInstance())
            if CurrentWorld and CurrentWorld:IsValid() then
                local CurrentAddress = CurrentWorld:GetAddress()
                for _, Candidate in ipairs(FindAllOf("ModActor_C") or {}) do
                    local CandidateOk, CandidateValid = pcall(function() return Candidate and Candidate:IsValid() end)
                    if CandidateOk and CandidateValid then
                        local WorldOk, CandidateWorld = pcall(function() return Candidate:GetWorld() end)
                        local CandidateWorldOk, CandidateWorldValid = pcall(function()
                            return CandidateWorld and CandidateWorld:IsValid()
                        end)
                        if WorldOk and CandidateWorldOk and CandidateWorldValid
                            and CandidateWorld:GetAddress() == CurrentAddress then
                            if Runtime.ModActor ~= Candidate then
                                AssetsAPI.ResetObjectCache()
                                LogDebug("Bound ModActor to the current world")
                            end
                            Runtime.ModActor = Candidate
                            break
                        end
                    end
                end
            end
            if HooksRegistered then
                return true
            end
            local OkClass, ModClass = pcall(StaticFindObject, Config.MOD_ACTOR_CLASS)
            if OkClass and ModClass and ModClass:IsValid() then
                if not ClassAttempted then
                    ClassAttempted = true
                    LogDebug("ModActor class found. Registering hooks...")
                    AssetsAPI.ResetObjectCache()
                    RegisterModHooks(nil)
                end
                return HooksRegistered or ClassAttempted
            end
            if not ClassLoadTried then
                ClassLoadTried = true
                Log("ModActor class not loaded yet; trying LoadAsset on the mod pak")
                pcall(LoadAsset, "/Game/Mods/GhostrunnerUGC/ModActor")
            end
            PollTicks = PollTicks + 1
            if PollTicks == 10 then
                LogWarn("ModActor still unavailable after 10 seconds; retries will continue silently. Check LogicMods/GhostrunnerUGC.pak, BPModLoaderMod, and whether a level is loaded")
            end
            return false
        end, 1000)
    end
end


-- 主界面添加 UGC 按钮
do
    local UEHelpers = require("UEHelpers")
    local Util = M.Util
    local WorldAPI = M.World
    local Log = Util.Log
    local LogDebug = Util.LogDebug
    local LogWarn = Util.LogWarn
    local LogError = Util.LogError
    local GetWorld = WorldAPI.GetWorld
    local PollOnGameThread = WorldAPI.PollOnGameThread
    local MenuLayout = M.MenuLayout
    function MenuLayout.Init()
        local LEGACY_SUBMENU_ORIGINAL_X = -210
        local State = {
            Menu = nil,
            Row = nil,
            RowAddress = nil,
            Available = nil,
            Height = nil,
            Desired = nil,
            Reposition = false,
            LegacyScale = nil,
            LegacyLeftShift = nil,
            NextFind = 0,
            NextWorldCheck = 0,
            LegacyDisarmed = false,
            LastError = nil,
        }
        local function IsValid(Object)
            if Object == nil then return false end
            local Ok, Valid = pcall(function() return Object:IsValid() end)
            return Ok and Valid == true
        end
        local function DisarmLegacyButtonTick()
            if State.LegacyDisarmed then return end
            local Found, Buttons = pcall(FindAllOf, "WBP_UGCMainMenuButton_C")
            if not Found or type(Buttons) ~= "table" then return end
            for _, Button in ipairs(Buttons) do
                if IsValid(Button) then
                    local RefOk, MenuRef = pcall(function() return Button.MainMenuRef end)
                    if RefOk and IsValid(MenuRef) then
                        local ClearOk = pcall(function() Button.MainMenuRef = nil end)
                        local CheckOk, StillValid = pcall(function()
                            local Current = Button.MainMenuRef
                            return Current ~= nil and Current:IsValid()
                        end)
                        if ClearOk and CheckOk and not StillValid then
                            State.LegacyDisarmed = true
                            LogDebug("Disabled the legacy UGC button Tick; Lua now manages submenu positioning")
                            return
                        end
                    end
                end
            end
        end
        local function FitSubmenu(Submenu, Scale, LeftShift)
            if not IsValid(Submenu) then return end
            local Pivot = 0
            if Scale ~= 1 then
                local PivotOk, Value = pcall(function()
                    return Submenu.RenderTransformPivot.X * Submenu:GetDesiredSize().X
                end)
                if PivotOk and type(Value) == "number" then Pivot = Value end
            end
            Submenu:SetRenderScale({ X = Scale, Y = 1 })
            Submenu:SetRenderTranslation({ X = LeftShift + (Scale - 1) * Pivot, Y = 0 })
        end
        local function ResetForMenu(Menu)
            State.Menu = Menu
            State.Row = nil
            State.RowAddress = nil
            State.Available = nil
            State.Height = nil
            State.Desired = nil
            State.Reposition = false
            State.LegacyScale = nil
            State.LegacyLeftShift = nil
        end
        local function RefreshNewLayoutSubmenu(Menu)
            if not State.Reposition then return end
            State.Reposition = false
            local Gr = Menu.VBoxButtonsGR
            if IsValid(Gr) and Gr:GetVisibility() == 0 then
                local Button = Menu.BtnGhostrunner
                if IsValid(Button) then
                    local Ok, Error = pcall(function()
                        Menu:RefreshSubMenuPosition(Button, Gr)
                    end)
                    if not Ok then LogWarn("GR submenu refresh failed: " .. tostring(Error)) end
                end
                return
            end
            local Hel = Menu.VBoxButtonsHEL
            if IsValid(Hel) and Hel:GetVisibility() == 0 then
                local Button = Menu.BtnHEL
                if IsValid(Button) then
                    local Ok, Error = pcall(function()
                        Menu:RefreshSubMenuPosition(Button, Hel)
                    end)
                    if not Ok then LogWarn("HEL submenu refresh failed: " .. tostring(Error)) end
                end
            end
        end
        local function IsMainMenuWorld(World)
            if not IsValid(World) then return false end
            local Ok, FullName = pcall(function() return World:GetFullName() end)
            return Ok and type(FullName) == "string"
                and FullName:find("/Levels/MainMenu/", 1, true) ~= nil
        end
        local function Update()
            local Menu = State.Menu
            local MenuOk = false
            if IsValid(Menu) then
                local ViewportOk, InViewport = pcall(function() return Menu:IsInViewport() end)
                MenuOk = ViewportOk and InViewport == true
            end
            if not MenuOk then
                State.Menu = nil
                State.Row = nil
                State.RowAddress = nil
                State.LegacyDisarmed = false
                local Now = os.clock()
                if Now < State.NextWorldCheck then return end
                State.NextWorldCheck = Now + 0.25
                local CurrentWorld = GetWorld(UEHelpers.GetGameInstance())
                if not IsMainMenuWorld(CurrentWorld) then return end
                if Now < State.NextFind then return end
                State.NextFind = Now + 0.75
                local Found, Candidate = pcall(FindFirstOf, "BP_PanelStartMenu_C")
                if not Found or not IsValid(Candidate) then return end
                local ViewportOk, InViewport = pcall(function() return Candidate:IsInViewport() end)
                if not ViewportOk or not InViewport then return end
                ResetForMenu(Candidate)
                Menu = Candidate
            end
            local VisibleOk, Visible = pcall(function() return Menu:IsVisible() end)
            if not VisibleOk or not Visible then return end
            local Canvas = Menu.CanvasMainMenu
            if not IsValid(Canvas) then return end
            local CanvasVisibleOk, CanvasVisible = pcall(function() return Canvas:IsVisible() end)
            if not CanvasVisibleOk or not CanvasVisible then return end
            DisarmLegacyButtonTick()
            local Row = Menu.HorBoxMainButtons
            if not IsValid(Row) then return end
            local RowAddress = Row:GetAddress()
            if State.RowAddress ~= RowAddress then
                State.Row = Row
                State.RowAddress = RowAddress
                State.Available = nil
                State.Height = nil
                State.Desired = nil
                State.Reposition = false
                State.LegacyScale = nil
                State.LegacyLeftShift = nil
            end
            local PlayerOk, Player = pcall(function() return Menu:GetOwningPlayer() end)
            if not PlayerOk or not IsValid(Player) then return end
            local Layout = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
            if not IsValid(Layout) then return end
            local Dpi = Layout:GetViewportScale(Player)
            local Viewport = Layout:GetViewportSize(Player)
            local Desired = Row:GetDesiredSize().X
            if Viewport.X <= 0 or Viewport.Y <= 0 or Dpi <= 0 or Desired <= 0 then return end
            local Available, Height = Viewport.X / Dpi, Viewport.Y / Dpi
            if State.Available == Available and State.Height == Height and State.Desired == Desired then
                if State.LegacyScale ~= nil and IsValid(Menu.VerBoxSubButtons) then
                    FitSubmenu(Menu.VerBoxSubButtons, State.LegacyScale, State.LegacyLeftShift)
                end
                RefreshNewLayoutSubmenu(Menu)
                return
            end
            State.Available, State.Height, State.Desired = Available, Height, Desired
            local Scale = math.min(1, math.max(1, Available - 72) / Desired)
            local Offset = math.max(0, Desired - Available) * Scale / 2
            Row:SetRenderScale({ X = Scale, Y = 1 })
            Row:SetRenderTranslation({ X = -Offset, Y = 0 })
            local Legacy = Menu.VerBoxSubButtons
            if IsValid(Legacy) then
                local SubmenuWidth = Legacy:GetDesiredSize().X
                local SlotPosition = Legacy.Slot:GetPosition()
                local SlotAlignment = Legacy.Slot:GetAlignment()
                if SlotPosition.X ~= LEGACY_SUBMENU_ORIGINAL_X then
                    Legacy.Slot:SetPosition({ X = LEGACY_SUBMENU_ORIGINAL_X, Y = SlotPosition.Y })
                    SlotPosition = Legacy.Slot:GetPosition()
                end
                local OriginalLeft = SlotPosition.X - SlotAlignment.X * SubmenuWidth
                local TargetLeft = (Available - Desired) * Scale / 2 - Offset
                local LeftShift = TargetLeft - OriginalLeft
                FitSubmenu(Legacy, Scale, LeftShift)
                State.LegacyScale = Scale
                State.LegacyLeftShift = LeftShift
                LogDebug(string.format("UGC menu layout (legacy): scale=%.3f, leftShift=%.2f, targetX=%.2f, slotX=%.2f, alignX=%.2f, submenuWidth=%.2f, rowWidth=%.2f, available=%.2f",
                    Scale, LeftShift, TargetLeft, SlotPosition.X, SlotAlignment.X, SubmenuWidth, Desired, Available))
            else
                State.LegacyScale = nil
                State.LegacyLeftShift = nil
                local Gr = Menu.VBoxButtonsGR
                if IsValid(Gr) then
                    FitSubmenu(Gr, Scale, 0)
                    local Hel = Menu.VBoxButtonsHEL
                    if IsValid(Hel) then FitSubmenu(Hel, Scale, 0) end
                    State.Reposition = Menu.State ~= 0
                    LogDebug(string.format("UGC menu layout (public): scale=%.3f", Scale))
                end
            end
        end
        local function Frame()
            local Ok, Error = pcall(Update)
            if not Ok then
                local Message = tostring(Error)
                if Message ~= State.LastError then
                    State.LastError = Message
                    LogWarn("UGC menu layout update failed: " .. Message)
                end
            end
        end
        if EngineTickAvailable and type(LoopInGameThreadAfterFrames) == "function" then
            LoopInGameThreadAfterFrames(1, Frame)
        else
            PollOnGameThread(function()
                Frame()
                return false
            end, 10)
        end
        return State
    end
end


-- 注册脚本
M.Summary.Init()
M.Hud.Init(M.Summary.OnPanelBaseShownPost)
M.MapFlow.Init()
M.ModActorEvents.Start()
M.JsonFiles.PreloadShortPaths()
M.MenuLayout.Init()
M.Util.Log("lua Loaded")
