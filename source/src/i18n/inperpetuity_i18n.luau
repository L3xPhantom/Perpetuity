-- Display-time translation. Game logic and saves stay in English; only drawn text changes.
-- The dictionaries are the index-aligned inperpetuity_text_en/_es/_ro files.
-- Any text without an entry is shown in English.
-- VISE stops a callback after 120000 steps, so set() must stay cheap: sentence forms come ready from
-- inperpetuity_text_forms.luau.
local DEFAULT="ro" -- "en", "es" or "ro": used until a language is chosen in Options.

local cliModule=require
local inGame=type(vise)=="table"
local function load(read)
local ok,value=pcall(read)
return if ok and type(value)=="table" then value else nil
end
local source=load(function()return if inGame then require("inperpetuity_text_en")else cliModule("./inperpetuity_text_en")end)
local forms=load(function()return if inGame then require("inperpetuity_text_forms")else cliModule("./inperpetuity_text_forms")end)
local texts={
es=load(function()return if inGame then require("inperpetuity_text_es")else cliModule("./inperpetuity_text_es")end),
ro=load(function()return if inGame then require("inperpetuity_text_ro")else cliModule("./inperpetuity_text_ro")end),
}

local I={language="en",languages={"en","es","ro"},names={en="English",es="Español",ro="Română"}}
-- Words that are also people's names. They keep their form when they fill a hole.
local people={Constant=true,Fox=true,Jack=true,West=true,White=true,Street=true}
local uppers={["á"]="Á",["é"]="É",["í"]="Í",["ó"]="Ó",["ú"]="Ú",["ü"]="Ü",["ñ"]="Ñ",["ă"]="Ă",["â"]="Â",["î"]="Î",["ș"]="Ș",["ț"]="Ț"}
local lowers={}
for low,up in pairs(uppers)do lowers[up]=low end
local CHAR="[%z\1-\127\194-\244][\128-\191]*"
local function upper(s)return(string.upper(s):gsub(CHAR,uppers))end
local function first(s,map,change)
local a=s:match("^"..CHAR)
if not a then return s end
return(map[a]or change(a))..s:sub(#a+1)
end
local function capital(s)return first(s,uppers,string.upper)end
local function small(s)return first(s,lowers,string.lower)end
local function core(s)
local lead=s:match("^%s*")
if #lead==#s then return s,"","" end
local tail=s:match("%s*$")
return s:sub(#lead+1,#s-#tail),lead,tail
end

local exact,folded,cache,made,count={}, {}, {}, {}, 0
local short=if forms then forms.short else nil
local long=if forms then forms.long else nil
local current={} -- text list of the shown language
-- The VISE overlay draws Latin-1 letters only and shows "?" for the rest, so those are replaced.
local plainLetters={["ă"]="a",["Ă"]="A",["ș"]="s",["Ș"]="S",["ț"]="t",["Ț"]="T"}
local plainSigns={["–"]="-",["—"]="-",["‘"]="'",["’"]="'",["‚"]="'",["“"]='"',["”"]='"',["„"]='"',["…"]="...",["•"]="·"}
local function plain(s)
return(s:gsub("[\196\200][\128-\191]",plainLetters):gsub("\226\128[\128-\191]",plainSigns))
end
local function clear()cache,made,count={}, {}, 0 end

local function build(code)
exact,folded={}, {}
clear()
current=texts[code]
if not current then return end
for i=1,forms.first-1 do
local key,value=source[i],current[i]
exact[key]=value or key
if value then
local k=key:lower()
if not folded[k]then folded[k]=value end
end
end
end

local function word(s,inside)
if inside and people[s]then return s end
local value=exact[s]
if value then return value end
value=folded[s:lower()]
if not value then return nil end
if s:upper()==s and s:find("%a%A*%a")then return upper(value)end
if s:lower()==s then return small(value)end
return if s:find("^%u")then capital(value)else value
end

local titles={St=true,Dr=true,Mr=true,Mrs=true,Jr=true,Ms=true}
-- True when the text continues into another sentence.
local function runsOn(s)
for before in s:gmatch("(%a*)[%.!%?][\"']?%s+%u")do if not titles[before]then return true end end
return s:find("\n",1,true)~=nil
end

local translate
local function fill(t,s,depth)
local text=current[t.i]
if not text or not s:find(t.longest,1,true)then return nil end
local got={s:match(t.pattern)}
if got[1]==nil then return nil end
local value={}
for i,hole in ipairs(t.holes)do
local v=got[i]
if v=="" and not hole.glued then return nil end
if runsOn(v)then return nil end
if hole.number then
if not v:find("^[%+%-%$]*%d[%d,%.]*$")and not v:find("^%d+:%d%d[ %a]*$")then return nil end
elseif t.letters<6 and(#v>40 or v:find("[%.!%?]%s"))then return nil end
value[hole.n]=v
end
return(text:gsub("{(%d)(~?)}",function(n,de)
local v=value[tonumber(n)]or""
local out=translate(v,depth+1,true)
if de=="~" and v:find("^%d[%d,]*$")then
local amount=tonumber((v:gsub(",","")))or 0
if amount>0 and amount%100==0 or amount%100>=20 then out..=" de" end
end
return out
end))
end
local function match(group,s,depth)
local a,b=group.opening[s:sub(1,3)]or{},group.open
local i,j=1,1
while a[i]or b[j]do
local t
if a[i]and(not b[j]or a[i].letters>=b[j].letters)then t=a[i]i+=1 else t=b[j]j+=1 end
local out=fill(t,s,depth)
if out then return out end
end
return nil
end

-- One sentence or fragment. Returns nil if there is no entry.
local function piece(s,depth,inside)
local out=word(s,inside)
if out then return out end
out=match(short,s,depth)
if out then return out end
local body,mark=s:match("^(.-%a.-)([%.:!%?]+)$")
if body then
out=word(body,inside)
if out then return out..mark end
end
return nil
end

local function sentences(s)
local list,from={},1
local at=1
while true do
local a,b=s:find("[%.!%?]+[\"']?%s+",at)
if not a then break end
local before=s:sub(from,a-1):match("(%a*)$")
if not titles[before]and s:find("^[^%l]",b+1)then
local gap=s:sub(a,b):match("%s+$")
table.insert(list,{s:sub(from,b-#gap),gap})
from=b+1
end
at=b+1
end
table.insert(list,{s:sub(from),""})
return list
end

local separators={"  /  "," / ","  vs  ","  |  ","   "}
function translate(s,depth,inside)
if depth>5 or not s:find("%a")then return s end
local lead,tail
s,lead,tail=core(s)
local out=word(s,inside)
if out then return lead..out..tail end
local a=s:find("\n",1,true)
if not a then
local many=runsOn(s)
out=if many then match(long,s,depth)else piece(s,depth,inside)
if out then return lead..out..tail end
end
if a then
local parts={}
for _,line in ipairs(string.split(s,"\n"))do table.insert(parts,translate(line,depth,inside))end
return lead..table.concat(parts,"\n")..tail
end
for _,mark in ipairs(separators)do
if s:find(mark,1,true)then
local parts={}
for _,part in ipairs(string.split(s,mark))do table.insert(parts,translate(part,depth+1,inside))end
return lead..table.concat(parts,mark)..tail
end
end
local list=sentences(s)
if #list>1 then
local parts,i={},1
while i<=#list do
local done
for n=math.min(5,#list-i+1),1,-1 do
if n==#list then continue end
local text=""
for k=i,i+n-1 do text..=list[k][1]..(if k<i+n-1 then list[k][2]else"")end
local found=word(text,inside)or if n==1 then piece(text,depth,inside)else match(long,text,depth)
if found then
table.insert(parts,found..list[i+n-1][2])
i+=n
done=true
break
end
end
if not done then table.insert(parts,list[i][1]..list[i][2])i+=1 end
end
return lead..table.concat(parts)..tail
end
return lead..s..tail
end

function I.tr(s)
if type(s)~="string" or I.language=="en" or s=="" then return s end
local out=cache[s]
if out then return out end
if made[s]and not exact[s]then return s end
if count>=4000 then clear()end
out=plain(translate(s,0,false))
cache[s]=out
made[out]=true
count+=1
return out
end
-- Marks text derived from a translation, such as a shortened label, as finished.
function I.done(s)
if I.language~="en" then made[s]=true end
return s
end
-- For text drawn by the game's own font.
function I.plain(s)return plain(I.tr(s))end

function I.set(code)
if not I.names[code]then code=DEFAULT end
if code~="en" and not(source and forms and texts[code])then code="en" end
if code==I.language then return end
I.language=code
build(code)
end
function I.next()
local at=table.find(I.languages,I.language)or 1
I.set(I.languages[at%#I.languages+1])
return I.language
end
function I.name()return I.names[I.language]end
I.default=DEFAULT

-- InPerpetuity.luau still calls this. Measuring cannot tell a missing letter, so nothing is decided here.
function I.probe()end

I.set(DEFAULT)
return I
