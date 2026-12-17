-- toolName = TNS|Headspeed Calculator|TNE
-- V2.2.12: native EdgeTX LVGL, TX16S MK3. No model writes.
-- Copyright (C) 2026 StevenBoyajian
-- SPDX-License-Identifier: GPL-3.0-or-later
-- https://github.com/StevenBoyajian
-- Distributed under GNU GPL v3 or later; see LICENSE. No warranty.
local factory={battery=1,cells=12,kv=535,gear=1,pinion=13,main=125,driver=20,driven=40,ratio=964,esc=80,
  lhi=390,llo=385,lmid=380,lend=370,hhi=400,hlo=395,hmid=390,hend=380,low=60,high=85}
local specs={{'battery',1,2},{'cells',1,24},{'kv',50,10000},{'gear',1,3},{'pinion',1,250},{'main',1,500},{'driver',1,250},{'driven',1,500},{'ratio',100,10000},{'esc',0,100},
  {'lhi',250,420},{'llo',250,420},{'lmid',250,420},{'lend',250,420},{'hhi',250,435},{'hlo',250,435},{'hmid',250,435},{'hend',250,435},{'low',0,100},{'high',0,100}}
local function copy(t) local r={} for k,v in pairs(t) do r[k]=v end return r end
local saved=copy(factory)
local p=copy(factory)
local draft,active
local page='main'
local pending,notice=nil,''
local paths={'/SCRIPTS/TOOLS/HeadSpeed.cfg','/SCRIPTS/TOOLS/HeadSpeed.bak'}
local slot=0
local function valid(t)
  for _,a in ipairs(specs) do local n=t[a[1]]; if type(n)~='number' or n~=math.floor(n) or n<a[2] or n>a[3] then return false end end
  return t.lhi>=t.llo and t.llo>=t.lmid and t.lmid>=t.lend and t.hhi>=t.hlo and t.hlo>=t.hmid and t.hmid>=t.hend and t.low<=t.high
end
local function encode(t,seq)
  local s='HS22,'..seq
  for _,a in ipairs(specs) do s=s..','..t[a[1]] end
  return s..',END'
end
local function readSlot(path)
  local f=io.open(path,'r'); if not f then return nil end
  local s=io.read(f,512); io.close(f)
  if type(s)~='string' or string.sub(s,1,5)~='HS22,' then return nil end
  local pos=6
  local function nextNumber()
    local stop=string.find(s,',',pos,true); if not stop then return nil end
    local n=tonumber(string.sub(s,pos,stop-1)); pos=stop+1; return n
  end
  local seq=nextNumber(); if not seq or seq<1 or seq~=math.floor(seq) then return nil end
  local t={}; for _,a in ipairs(specs) do t[a[1]]=nextNumber() end
  if string.sub(s,pos)~='END' or not valid(t) or encode(t,seq)~=s then return nil end
  return t,seq
end
local generation=0
local function loadSettings()
  for i,path in ipairs(paths) do
    local ok,t,seq=pcall(readSlot,path)
    if ok and t and seq>generation then saved=t; generation=seq; slot=i end
  end
  p=copy(saved)
end
local function persist(t)
  if not valid(t) then return false end
  local dest=slot==1 and 2 or 1
  local seq=generation+1
  local f=io.open(paths[dest],'w'); if not f then return false end
  local ok=pcall(io.write,f,encode(t,seq)); local closed=pcall(io.close,f)
  if not ok or not closed then return false end
  local check,n=readSlot(paths[dest]); if not check or n~=seq or encode(check,n)~=encode(t,seq) then return false end
  slot=dest; generation=seq; return true
end
local C,results={},{}
local exiting=false
local function round(v) return math.floor(v+0.5) end
local function calc()
  local r=p.gear==3 and p.ratio/100 or p.main/p.pinion
  if p.gear==2 then r=r*p.driven/p.driver end
  local prefix=p.battery==1 and "l" or "h"
  local m=p[prefix.."mid"]/100
  local flo,fhi,last=p[prefix.."lo"]/100,p[prefix.."hi"]/100,p[prefix.."end"]/100
  local motor=p.cells*p.kv*m*p.esc/100
  local function rpm(v) return round(p.cells*p.kv*v*p.esc/100/r) end
  results.base=tostring(rpm(m))
  results.fresh=rpm(flo)..' - '..rpm(fhi)
  results.last=tostring(rpm(last))
  results.mid=string.format('Baseline  %.2f V/cell',m)
  results.fv=string.format('%.2f - %.2f V/cell',flo,fhi)
  results.ev=string.format('%.2f V/cell',last)
  results.ratio=string.format('%.2f:1',r)
  results.motor=tostring(round(motor)) -- EdgeTX-safe formatting; no string methods
  results.voltage=string.format('%.1f V',p.cells*m)
  results.esc=p.esc..'%'
  results.reserve=(100-p.esc)..'%'
end
local function setter(k) return function(v) active[k]=v; if active==p then calc() end end end
local function text(x,y,w,h,t,font,align,vis)
  return lvgl.label({x=x,y=y,w=w,h=h,text=t,font=font or STDSIZE,color=C.white,align=align or LEFT,visible=vis})
end
local function result(x,y,w,h,k,font,align)
  return text(x,y,w,h,function() return results[k] end,font,align)
end
local function rect(x,y,w,h,color)
  return lvgl.rectangle({x=x,y=y,w=w,h=h,color=color,filled=true})
end
local function button(parent,x,y,w,h,t,fn)
  local opts={x=x,y=y,w=w,h=h,text=t,press=fn,color=C.field,textColor=C.white,font=STDSIZE}
  if parent then return lvgl.button(parent,opts) end
  return lvgl.button(opts)
end
-- Dedicated native LVGL numeric entry page. Screen transitions happen in run(),
-- outside the button callback, and returning recreates numberEdit controls.
local editor
local function keypad(k,title,lo,hi,decimal)
  local value=active[k]
  editor={target=active,key=k,title=title,lo=lo,hi=hi,decimal=decimal,
    buffer=decimal and string.format('%.2f',value/100) or tostring(value),
    fresh=true,back=page}
  pending='keypad'
end
local function finishEntry()
  pending=editor.back
  editor=nil
end
local function drawKeypad()
  local e=editor
  page='keypad'; lvgl.clear()
  rect(0,0,800,480,C.bg); rect(0,0,800,46,C.field)
  text(18,8,764,32,'Enter '..e.title,STDSIZE)
  local function fmt(n) return e.decimal and string.format('%.2f',n/100) or tostring(n) end
  text(18,54,764,28,'Allowed range: '..fmt(e.lo)..' - '..fmt(e.hi),STDSIZE,CENTER)
  rect(190,87,420,54,C.panel)
  local valueLabel=text(190,87,420,54,e.buffer,DBLSIZE,CENTER)
  local errorLabel=text(18,366,764,28,'',STDSIZE,CENTER)
  local function refreshEntry(msg)
    lvgl.set(valueLabel,{text=e.buffer=='' and ' ' or e.buffer})
    lvgl.set(errorLabel,{text=msg or ''})
  end
  local keys={'7','8','9','4','5','6','1','2','3',e.decimal and '.' or 'CLR','0','DEL'}
  for i,key in ipairs(keys) do
    local digit=key
    button(nil,190+((i-1)%3)*142,147+math.floor((i-1)/3)*54,136,48,digit,function()
      if digit=='CLR' then e.buffer=''; e.fresh=false
      elseif digit=='DEL' then e.buffer=string.sub(e.buffer,1,-2); e.fresh=false
      else
        if e.fresh then e.buffer=''; e.fresh=false end
        if digit=='.' then
          if string.find(e.buffer,'.',1,true) then return end
          if e.buffer=='' then e.buffer='0' end
        elseif e.decimal then
          local dot=string.find(e.buffer,'.',1,true)
          if dot and #e.buffer-dot>=2 then return end
        end
        if #e.buffer<8 then e.buffer=e.buffer..digit end
      end
      refreshEntry()
    end)
  end
  button(nil,190,406,205,58,'Cancel',function() finishEntry() end)
  button(nil,405,406,205,58,'OK',function()
    local n=tonumber(e.buffer)
    if n and e.decimal then n=round(n*100) end
    if not n or n<e.lo or n>e.hi or n~=math.floor(n) then
      refreshEntry('Invalid value - enter '..fmt(e.lo)..' to '..fmt(e.hi)); return
    end
    e.target[e.key]=n
    if e.target==p then calc() end
    finishEntry()
  end)
end
local function number(k,title,x,y,lo,hi,vis,decimal)
  text(x,y,174,24,title,STDSIZE,LEFT,vis)
  local opts={x=x,y=y+27,w=126,h=40,min=lo,max=hi,get=function() return active[k] end,set=setter(k),visible=vis}
  if decimal then opts.display=function(v) return string.format('%.2f',v/100) end end
  lvgl.numberEdit(opts)
  lvgl.button({x=x+132,y=y+27,w=42,h=40,text='#',color=C.field,textColor=C.white,visible=vis,press=function() keypad(k,type(title)=='function' and title() or title,lo,hi,decimal) end})
end
local function choice(k,title,x,y,values)
  text(x,y,174,24,title)
  lvgl.choice({x=x,y=y+27,w=174,h=40,title=title,values=values,get=function() return active[k] end,set=setter(k)})
end
local function drawMain()
  page="main"; active=p
  if not lvgl then return end
  C.white=lcd.RGB(255,255,255); C.bg=lcd.RGB(9,16,27); C.panel=lcd.RGB(16,30,48)
  C.field=lcd.RGB(26,42,60); C.line=lcd.RGB(51,65,85); C.green=lcd.RGB(74,222,128); C.red=lcd.RGB(248,113,113); C.amber=lcd.RGB(251,191,36)
  calc(); lvgl.clear()
  rect(0,0,800,480,C.bg)
  rect(0,0,800,46,C.field)
  rect(398,54,384,228,C.panel)
  text(18,8,520,32,'Headspeed Calculator',STDSIZE)
  text(570,10,74,28,'V2.2.12',SMLSIZE,RIGHT)
  rect(18,46,764,1,C.line)
  rect(390,54,1,410,C.line)
  choice('battery','Battery type',18,64,{'LiPo','HV LiPo'})
  number('cells','Cells (S)',204,64,1,24)
  number('kv','Motor Kv',18,136,50,10000)
  choice('gear','Gearing type',204,136,{'Single','Compound','Manual'})
  local geared=function() return p.gear~=3 end
  local compound=function() return p.gear==2 end
  local manual=function() return p.gear==3 end
  number('pinion','Motor pinion',18,208,1,250,geared)
  number('main',function() return p.gear==2 and 'First driven' or 'Main gear' end,204,208,1,500,geared)
  number('driver','Second driver',18,280,1,250,compound)
  number('driven','Final driven',204,280,1,500,compound)
  number('ratio','Motor : rotor ratio',18,208,100,10000,manual,true)
  text(18,352,240,28,'ESC output')
  result(262,352,116,28,'esc',MIDSIZE,RIGHT)
  lvgl.slider({x=18,y=386,w=360,h=38,min=0,max=100,get=function() return p.esc end,set=setter('esc')})
  button(nil,18,436,174,36,'Reset ESC',function() p.esc=saved.esc; calc() end)
  text(204,440,174,30,'# = direct entry',SMLSIZE,CENTER)
  -- Results: distinct type hierarchy and generous label/value separation.
  text(408,60,364,30,'ESTIMATED HEADSPEED',STDSIZE,CENTER)
  result(420,94,250,76,'base',XXLSIZE or DBLSIZE,RIGHT)
  text(680,132,88,32,'RPM',STDSIZE,LEFT)
  result(408,174,364,25,'mid',SMLSIZE,CENTER)
  rect(410,202,360,1,C.line)
  rect(598,211,1,57,C.line)
  text(406,208,188,24,'Fresh pack',SMLSIZE,CENTER)
  text(604,208,170,24,'End of flight',SMLSIZE,CENTER)
  result(406,233,188,28,'fresh',STDSIZE,CENTER)
  result(604,233,170,28,'last',STDSIZE,CENTER)
  result(406,260,188,22,'fv',SMLSIZE,CENTER)
  result(604,260,170,22,'ev',SMLSIZE,CENTER)
  local rows={{'Gear ratio','ratio'},{'Motor RPM','motor'},{'Pack voltage','voltage'}}
  for i,row in ipairs(rows) do
    local y=285+(i-1)*32
    text(410,y,180,29,row[1],STDSIZE,LEFT)
    result(600,y,174,29,row[2],STDSIZE,RIGHT)
  end
  rect(408,383,366,1,C.line)
  text(410,389,272,28,'Governor headroom*',STDSIZE,LEFT)
  result(686,389,88,28,'reserve',STDSIZE,RIGHT)
  -- The bar now represents remaining headroom, matching the percentage.
  rect(410,423,364,10,C.line)
  lvgl.rectangle({x=410,y=423,w=1,h=10,filled=true,size=function() return math.max(1,round(364*(100-p.esc)/100)),10 end,visible=function() return p.esc<100 end,color=function() return p.esc>p.high and C.red or (p.esc<p.low and C.amber or C.green) end})
  text(408,443,366,25,'* Theoretical estimate',SMLSIZE,CENTER)
  -- Native LVGL settings glyph (U+F013); no drawing or focus mask.
  -- Keep the original control alive through ENTER/touch release.
  -- Opening Setup on press can let the release reach the next page.
  local setupPressed=false
  lvgl.momentaryButton({x=651,y=5,w=60,h=36,text="\239\128\147",
    press=function()
      setupPressed=true
    end,
    release=function()
      if not setupPressed then return end
      setupPressed=false
      if page~='main' or exiting or pending then return end
      draft=copy(saved); notice=''; pending='defaults'
    end,
    color=C.field,textColor=C.white,cornerRadius=4})
  button(nil,718,5,64,36,'Exit',function() exiting=true end)
end
local function drawSetup(tab)
  page=tab; active=draft; lvgl.clear()
  rect(0,0,800,480,C.bg); rect(0,0,800,46,C.field)
  text(18,8,500,32,'Headspeed Calculator - Setup')
  local tabs={{'Defaults','defaults'},{'Voltages','voltages'},{'Governor','governor'},{'About','about'}}
  -- Build the navigation tabs before actions that can leave Setup.
  -- A repeated ENTER on the current tab must not rebuild the page.
  for i,t in ipairs(tabs) do
    local target=t[2]
    button(nil,18+(i-1)*194,55,184,39,t[1],function()
      if page~=target then pending=target end
    end)
  end
  if tab=='defaults' then
    choice('battery','Battery type',18,108,{'LiPo','HV LiPo'})
    number('cells','Cells (S)',212,108,1,24)
    number('kv','Motor Kv',406,108,50,10000)
    choice('gear','Gearing type',600,108,{'Single','Compound','Manual'})
    local geared=function() return draft.gear~=3 end
    local compound=function() return draft.gear==2 end
    number('pinion','Motor pinion',18,184,1,250,geared)
    number('main',function() return draft.gear==2 and 'First driven' or 'Main gear' end,212,184,1,500,geared)
    number('driver','Second driver',406,184,1,250,compound)
    number('driven','Final driven',600,184,1,500,compound)
    number('ratio','Motor : rotor ratio',18,184,100,10000,function() return draft.gear==3 end,true)
    number('esc','Default ESC (%)',18,260,0,100)
    button(nil,212,287,274,40,'Save current as default',function()
      for i=1,10 do local k=specs[i][1]; draft[k]=p[k] end
      notice='Current values copied; press Save'; pending='defaults'
    end)
    button(nil,500,287,274,40,'Load saved defaults',function()
      draft=copy(saved); p=copy(saved); notice=''; pending='main'
    end)
  elseif tab=='voltages' then
    text(18,105,764,30,'Operating voltage per cell',STDSIZE,CENTER)
    text(335,139,174,24,'LiPo',STDSIZE,CENTER); text(555,139,174,24,'HV LiPo',STDSIZE,CENTER)
    local rows={{'Fresh pack high','hi'},{'Fresh pack low','lo'},{'Baseline','mid'},{'End of flight','end'}}
    for i,r in ipairs(rows) do
      local y=165+(i-1)*57
      text(18,y+11,300,32,r[1])
      for j,pre in ipairs({'l','h'}) do
        local k=pre..r[2]; local x=j==1 and 335 or 555; local hi=j==1 and 420 or 435
        lvgl.numberEdit({x=x,y=y,w=126,h=40,min=250,max=hi,get=function() return draft[k] end,set=setter(k),display=function(v) return string.format('%.2f',v/100) end})
        lvgl.button({x=x+132,y=y,w=42,h=40,text='#',color=C.field,textColor=C.white,press=function() keypad(k,r[1],250,hi,true) end})
      end
    end
  elseif tab=='governor' then
    text(18,112,764,32,'Preferred ESC output range',STDSIZE,CENTER)
    number('low','Minimum (%)',105,166,0,100)
    number('high','Maximum (%)',485,166,0,100)
    text(18,260,764,32,'Below minimum: amber / Above maximum: red',STDSIZE,CENTER)
    text(18,306,764,32,'Guidance only - not universal ESC operating limits.',SMLSIZE,CENTER)
  else
    text(18,115,764,45,'Headspeed Calculator V2.2.12',MIDSIZE,CENTER)
    text(18,173,764,32,'Developed by StevenBoyajian',STDSIZE,CENTER)
    text(18,210,764,32,'Copyright (C) 2026 StevenBoyajian',STDSIZE,CENTER)
    text(18,247,764,32,'github.com/StevenBoyajian',STDSIZE,CENTER)
    text(18,288,764,32,'GNU General Public License v3 or later',STDSIZE,CENTER)
    text(18,330,764,32,'Developed for the RC helicopter community.',SMLSIZE,CENTER)
    text(18,360,764,32,'Provided without warranty. Verify actual RPM.',SMLSIZE,CENTER)
  end
  if tab~='about' then
    text(18,394,764,30,function() return notice end,SMLSIZE,CENTER)
    button(nil,18,434,260,38,'Restore factory defaults',function()
      draft=copy(factory); notice='Factory values staged; press Save'; pending=tab
    end)
    button(nil,620,434,162,38,'Save',function()
      if not valid(draft) then notice='Check voltage order and governor limits'; return end
      local ok,written=pcall(persist,draft)
      if not ok or not written then notice='SD save failed - settings not applied'; return end
      saved=copy(draft); p=copy(saved); pending='main'
    end)
  end
  -- Same on-screen position, but Cancel is no longer created first.
  button(nil,690,5,92,36,'Cancel',function() pending='main' end)
end
local function init()
  if not lvgl then return end
  loadSettings(); drawMain()
end
local function run(event)
  if not lvgl then
    if event==EVT_VIRTUAL_EXIT then return 2 end
    lcd.drawText(10,10,'EdgeTX LVGL support required',0)
    return 0
  end
  if exiting then return 2 end
  if page=='keypad' and editor and event~=nil and event==EVT_VIRTUAL_EXIT then finishEntry() end
  if pending then
    local nextPage=pending; pending=nil
    if nextPage=='main' then drawMain()
    elseif nextPage=='keypad' then drawKeypad()
    else drawSetup(nextPage) end
  end
  return 0
end
return {init=init,run=run,useLvgl=true}
