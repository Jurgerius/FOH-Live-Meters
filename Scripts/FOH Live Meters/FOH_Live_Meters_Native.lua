-- @description FOH Live Meters – recording and playback meter bridge
-- @version 1.7.4
-- @about Displays the active project’s channels in track control panel order.
--        Settings controls the view, layout, meter scale, range and ballistics.
--        Click a meter or its dBFS value to clear the peak and clip.
--        Alt/Option-click clears all project tracks, including their REAPER peak holds.
--        Right-click to dock the panel or toggle history.
--        Both meters use the selected source: input/pre-fader audio or REAPER's post-fader peaks.
local r = reaper
local settings="FOH Live Meters"
local defaultHistorySeconds,maxHistorySeconds=3,10
local onMac=r.GetOS():match("OSX") or r.GetOS():match("macOS")
local scriptFolder=debug.getinfo(1,"S").source:sub(2):match("^(.*[/\\])")
local settingsTitle="FOH | Meter Settings"
local function savedNumber(key,default,minValue,maxValue)
  local n=math.tointeger(tonumber(r.GetExtState(settings,key)))
  if n and n>=minValue and n<=maxValue then return n end
  return default
end
local function defaultBallistics(meterType)
  if meterType==2 then return 300,300 end
  return 0,250
end
local function readPreferences()
  local oldScale=savedNumber("meterMode",1,1,3)
  local meterType=savedNumber("meterType",oldScale==3 and 2 or 1,1,2)
  local attack,release=defaultBallistics(meterType)
  local minDB=savedNumber("meterMin",-60,-150,23)
  return {
    showHistory=savedNumber("showHistory",0,0,1),
    fitAll=savedNumber("fitAll",0,0,1),
    historySeconds=savedNumber("historySeconds",defaultHistorySeconds,1,maxHistorySeconds),
    historySmoothing=savedNumber("historySmoothing",0,0,1),
    meterSource=savedNumber("meterSource",1,1,2),
    meterMode=math.min(2,oldScale),
    meterMin=minDB,
    meterMax=savedNumber("meterMax",math.max(0,minDB+1),minDB+1,24),
    meterType=meterType,
    meterAttack=savedNumber("meterAttack",attack,0,5000),
    meterRelease=savedNumber("meterRelease",release,0,5000)
  }
end
local function notifyPreferences()
  r.SetExtState(settings,"settingsRevision",tostring(r.time_precise()),false)
end
local function updatePreferences(p,changes)
  local changed=false
  for key,value in pairs(changes) do
    if p[key]~=value then
      p[key]=value
      r.SetExtState(settings,key,tostring(value),true)
      changed=true
    end
  end
  if changed then notifyPreferences() end
end

local settingsWidth,settingsHeight=520,492
local fields={
  {key="meterMin",label="Min (dBFS)",low=-150,high=23},
  {key="meterMax",label="Max (dBFS)",low=-149,high=24},
  {key="meterAttack",label="Attack (ms)",low=0,high=5000},
  {key="meterRelease",label="Release (ms)",low=0,high=5000},
  {key="historySeconds",label="Seconds",low=1,high=maxHistorySeconds}
}
local function settingsView()
  local p=readPreferences()
  local revision=r.GetExtState(settings,"settingsRevision")
  local editing,value,selected,message
  local function edit(index)
    editing,value,selected,message=index,tostring(p[fields[index].key]),true,nil
  end
  local function commit(leave)
    if not editing then return true end
    local field=fields[editing]
    local n=math.tointeger(tonumber(value))
    if not n or n<field.low or n>field.high then
      message=string.format("Enter a whole number from %d to %d.",field.low,field.high)
    elseif (editing==1 and n>=p.meterMax) or (editing==2 and n<=p.meterMin) then
      message="Minimum must be below maximum."
    else
      updatePreferences(p,{[field.key]=n})
      editing,message=nil,nil
      return true
    end
    if leave then editing=nil end
    return false
  end

  return function(key,clicked,x,y,scale,lostFocus)
    local current=r.GetExtState(settings,"settingsRevision")
    if current~=revision then p,revision=readPreferences(),current end
    if key<0 then commit(true) return false end
    if key==27 then
      if not editing then return false end
      editing,message=nil,nil
    elseif editing then
      if key==13 then
        commit(false)
      elseif key==9 then
        local step=gfx.mouse_cap & 8 == 0 and 1 or -1
        local nextField=(editing-1+step)%#fields+1
        if commit(false) then edit(nextField) end
      elseif key==1 then
        selected=true
      elseif key==8 or key==0x64656c then
        value=selected and "" or value:sub(1,-2)
        selected,message=false,nil
      elseif (key>=48 and key<=57) or (key==45 and fields[editing].low<0) then
        if selected then value="" end
        if #value<5 and (key~=45 or value=="") then value=value..string.char(key) end
        selected,message=false,nil
      end
    elseif key==9 then
      edit(1)
    end
    if lostFocus then commit(true) end

    local mx,my=(gfx.mouse_x-x)/scale,(gfx.mouse_y-y)/scale
    local function color(rgb)
      gfx.set(((rgb>>16)&255)/255,((rgb>>8)&255)/255,(rgb&255)/255,1)
    end
    local function box(left,top,w,h,rgb)
      color(rgb)
      gfx.rect(x+left*scale,y+top*scale,w*scale,h*scale,1)
    end
    local function text(left,top,content,rgb)
      color(rgb)
      gfx.x,gfx.y=x+left*scale,y+top*scale
      gfx.drawstr(content)
    end
    local function hover(left,top,w,h)
      return mx>=left and mx<left+w and my>=top and my<top+h
    end
    local function button(left,top,w,content,active)
      local over=hover(left,top,w,29)
      box(left,top,w,29,active and 0x2d678e or (over and 0x484848 or 0x353535))
      text(left+10,top+(29-gfx.texth/scale)/2,content,0xf4f4f4)
      return clicked and over
    end
    local function choose(top,caption,options,active)
      text(20,top+7,caption,0xd0d0d0)
      for i,label in ipairs(options) do
        if button(154+(i-1)*177,top,169,label,i==active) then
          commit(true)
          return i
        end
      end
    end
    local function number(index,left,top)
      local field=fields[index]
      local focus=editing==index
      local over=hover(left,top,169,29)
      if clicked and over and not focus then
        commit(true)
        edit(index)
        focus=true
      end
      box(left,top,169,29,focus and 0x284e67 or (over and 0x484848 or 0x353535))
      local shown=focus and value or tostring(p[field.key])
      if focus and selected then box(left+96,top+4,65,21,0x3b7193) end
      local ty=top+(29-gfx.texth/scale)/2
      text(left+9,ty,field.label,0xd0d0d0)
      text(left+102,ty,shown..(focus and not selected and "|" or ""),0xf4f4f4)
      return over
    end

    box(0,0,settingsWidth,settingsHeight,0x222222)
    gfx.setfont(1,"Arial",math.max(1,math.floor(19*scale)),98)
    text(20,16,"Meter Settings",0xf4f4f4)
    gfx.setfont(2,"Arial",math.max(1,math.floor(14*scale)))
    local view=choose(53,"View",{"Meters only","Meters + history"},p.showHistory+1)
    if view then updatePreferences(p,{showHistory=view-1}) end
    local source=choose(90,"Signal source",{"Input / pre-fader","Post-fader"},p.meterSource)
    if source then updatePreferences(p,{meterSource=source}) end
    local mode=choose(127,"Scale",{"Expanded dBFS","Linear dBFS"},p.meterMode)
    if mode then updatePreferences(p,{meterMode=mode}) end
    local meterType=choose(164,"Meter type",{"Peak","VU-style (peak-based)"},p.meterType)
    if meterType and meterType~=p.meterType then
      local attack,release=defaultBallistics(meterType)
      updatePreferences(p,{meterType=meterType,meterAttack=attack,meterRelease=release})
    end
    text(20,208,"Range",0xd0d0d0)
    local minField=number(1,154,201)
    local maxField=number(2,331,201)
    text(20,245,"Ballistics",0xd0d0d0)
    local attackField=number(3,154,238)
    local releaseField=number(4,331,238)
    text(20,282,"History length",0xd0d0d0)
    local historyField=number(5,154,275)
    local smoothing=choose(312,"History smoothing",{"Off","On"},p.historySmoothing+1)
    if smoothing then updatePreferences(p,{historySmoothing=smoothing-1}) end
    local layout=choose(349,"Fit all meters",{"Off","On"},p.fitAll+1)
    if layout then updatePreferences(p,{fitAll=layout-1}) end
    if clicked and not (minField or maxField or attackField or releaseField or historyField) then commit(true) end
    gfx.setfont(3,"Arial",math.max(1,math.floor(12*scale)))
    local detail=message or (editing and "Enter or leave the field to save.") or "0 ms follows the selected signal source."
    text(20,398,detail,message and 0xf1bf73 or 0xb8b8b8)
    gfx.setfont(2)
    return not button(414,444,86,"Close")
  end
end

local function settingsWindow()
  if r.GetExtState(settings,"settingsWindowOpen")=="1" then return end
  r.SetExtState(settings,"settingsWindowOpen","1",false)
  r.atexit(function() r.DeleteExtState(settings,"settingsWindowOpen",false) end)
  gfx.ext_retina=1
  gfx.init(settingsTitle,settingsWidth,settingsHeight,0)
  gfx.clear=0x222222
  local draw=settingsView()
  local previousDown,hadFocus=true,false
  local function render()
    local key=gfx.getchar()
    local state=gfx.getchar(65537)
    local focused=state>0 and state & 2 ~= 0
    local down=gfx.mouse_cap & 1 ~= 0
    local factor=(onMac and gfx.ext_retina) or 1
    local scale=math.min(factor,gfx.w/settingsWidth,gfx.h/settingsHeight)
    if key<0 then draw(key,false,0,0,1,true) return end
    if scale>0 and not draw(key,down and not previousDown,
      (gfx.w-settingsWidth*scale)/2,(gfx.h-settingsHeight*scale)/2,scale,hadFocus and not focused) then return end
    previousDown,hadFocus=down,focused
    gfx.update()
    r.defer(render)
  end
  render()
end
if (...)=="settings" then
  settingsWindow()
  return
end

local preferences=readPreferences()
local mode,floorDB,ceilingDB=preferences.meterMode,preferences.meterMin,preferences.meterMax
local showHistory=preferences.showHistory==1
local fitAll=preferences.fitAll==1
local meterSource=preferences.meterSource
local source
local attack,release=preferences.meterAttack,preferences.meterRelease
local attackMix,releaseMix=1,1
local hasNativeInput=r.FOH_InputStart and r.FOH_InputStop and r.FOH_InputUpdate and r.FOH_InputReadMeterSpan
local inputSession,inputArray,lastInputUpdate=0,nil,-math.huge
local inputFresh=false
local nextInputStart=0
local deviceInputs=0
local historySeconds=preferences.historySeconds
local historySmoothing=preferences.historySmoothing==1
local historyRate=100
local historyCapacity=historyRate*maxHistorySeconds
local historyLength=historyRate*historySeconds
local playbackTracks={}
local playbackTick,playbackStart,playbackTime
local playbackRate,playbackEdit,playbackEpoch=48000,nil,0
local playbackFrame=0
local playbackSamples,playbackPeaks
local plotPeaks=r.new_array(2*historyCapacity)
local postTick
local displayScale=1
local function px(n)
  return math.floor(n*displayScale+0.5)
end
local C = {
  bg=0x222222, panel=0x333333, well=0x262626,
  readout=0x1c1c1c, edge=0x181818,
  text=0xf4f4f4, secondary=0xd0d0d0, dim=0x999999,
  hot=0xf1bf73, clip=0xff6663, rec=0xc32c3a, armed=0xa32933,
  play=0x205a96, pause=0x91600e, stop=0x34434a
}
local tracks, groups, history = {}, {}, {}
local project, total, readyCount, lastScan, lastDraw = nil, 0, 0, -1, -1
local badgeChars=2
local layoutRevision=0
local atlasDirty, atlasHeight, atlasWidth = true, 0, 0
local lastMouse = false

local function color(rgb)
  gfx.set(((rgb >> 16) & 255)/255, ((rgb >> 8) & 255)/255, (rgb & 255)/255, 1)
end
local function rect(x,y,w,h,c)
  if w <= 0 or h <= 0 then return end
  color(c)
  gfx.rect(math.floor(x),math.floor(y),math.floor(w),math.floor(h),1)
end
local fontSlots={}
local nextFontSlot=1
local function font(size,bold)
  size=math.min(100,px(size))
  local key=bold and -size or size
  for slot,cached in ipairs(fontSlots) do
    if cached==key then
      gfx.setfont(slot)
      return
    end
  end
  gfx.setfont(nextFontSlot,"Arial",size,bold and 98 or 0)
  fontSlots[nextFontSlot]=key
  nextFontSlot=nextFontSlot%16+1
end
local function label(x,y,s,c)
  color(c)
  gfx.x, gfx.y = math.floor(x+0.5),math.floor(y+0.5)
  gfx.drawstr(s)
end
local function inputMapping(t)
  local src = math.floor(r.GetMediaTrackInfo_Value(t,"I_RECINPUT"))
  if src < 0 or src & 4096 ~= 0 then return src,0,0 end
  local first = (src & 1023) + 1
  local channels = 1
  if src & 2048 ~= 0 then channels = math.floor(r.GetMediaTrackInfo_Value(t,"I_NCHAN"))
  elseif src & 1024 ~= 0 then channels = 2 end
  return src,first,channels
end
local function inputStatus(t, available, armed, src, first, channels)
  if src < 0 then return "No input", false end
  if src & 4096 ~= 0 then return "MIDI input", false end
  local last = first+channels-1
  local input = channels == 1 and ("IN "..first) or ("IN "..first.."–"..last)
  if last > available then return input.." unavailable on this device", false end
  if r.GetMediaTrackInfo_Value(t,"I_RECMODE") ~= 0 then return input.." · Check record mode", false end
  if not armed then return input.." · Not armed", false end
  return input.." · Armed", true
end
local function newMeter()
  return {hold=-math.huge,current=-math.huge,clip=false}
end
local function scan()
  total,readyCount = r.CountTracks(project),0
  local fresh,freshGroups,active,activeTracks={},{},{},{}
  local layoutChanged=#groups~=total
  local available = r.GetNumAudioInputs()
  deviceInputs=available
  badgeChars=2
  for i=1,total do
    local ptr = r.GetTrack(project,i-1)
    local id = r.GetTrackGUID(ptr)
    local _,name = r.GetTrackName(ptr)
    activeTracks[id]=true
    local armed=r.GetMediaTrackInfo_Value(ptr,"I_RECARM")~=0
    local src,first,channels=inputMapping(ptr)
    local status,ready = inputStatus(ptr,available,armed,src,first,channels)
    if ready then readyCount=readyCount+1 end
    local number=string.format("%02d",i)
    local lanes=math.max(1,channels)
    local previous=groups[i]
    if not previous or previous.lanes~=lanes then layoutChanged=true end
    if not previous or previous.id~=id or previous.name~=name then atlasDirty=true end
    freshGroups[i]={id=id,name=name,number=number,armed=armed,lanes=lanes,first=#fresh+1,last=#fresh+lanes}
    badgeChars=math.max(badgeChars,#number)
    for lane=1,lanes do
      local inputChannel=first+lane-1
      local input=first>=1 and inputChannel<=math.min(available,256) and inputChannel-1 or nil
      local key=id.."/"..lane
      local badge,channel=number,nil
      if lanes==2 and src & 2048==0 then
        channel=lane==1 and "L" or "R"
        badge=number..channel
      elseif lanes>1 then
        channel=tostring(lane)
        badge=number.."."..channel
      end
      local m=history[key]
      if not m or m.input~=input or m.lanes~=lanes then m=newMeter() end
      m.input,m.lanes=input,lanes
      active[key]=m
      fresh[#fresh+1]={id=id,key=key,ptr=ptr,name=name,number=number,badge=badge,channel=channel,
        status=status,ready=ready,armed=armed,lane=lane,lanes=lanes,input=input,mem=m}
    end
  end
  for id,playback in pairs(playbackTracks) do
    if not activeTracks[id] then
      r.DestroyAudioAccessor(playback.accessor)
      playbackTracks[id]=nil
    end
  end
  if layoutChanged then layoutRevision=layoutRevision+1 end
  tracks,groups,history=fresh,freshGroups,active
end
local function cropped(s,width)
  if gfx.measurestr(s) <= width then return s end
  local dots = "…"
  local lo,hi=0,utf8.len(s) or 0
  while lo<hi do
    local mid=(lo+hi+1)//2
    local prefix=s:sub(1,utf8.offset(s,mid+1)-1)
    if gfx.measurestr(prefix..dots)<=width then lo=mid else hi=mid-1 end
  end
  return s:sub(1,utf8.offset(s,lo+1)-1)..dots
end
-- Rotate names when the atlas changes, then copy them at native resolution.
local atlasFirst,atlasLast
local function cacheNames(width,height,first,last)
  if not atlasDirty and atlasWidth==width and atlasHeight==height
      and atlasFirst==first and atlasLast==last then return end
  atlasWidth,atlasHeight,atlasDirty=width,height,false
  atlasFirst,atlasLast=first,last
  local dest=gfx.dest
  gfx.setimgdim(0,-1,-1)
  gfx.setimgdim(0,width*16,height*math.ceil((last-first+1)/16))
  gfx.dest=0
  font(15,true)
  for i=first,last do
    local x=((i-first)%16)*width+px(2)
    local y=((i-first)//16)*height+px(1)
    local name=cropped(groups[i].name,width-px(5))
    label(x,y,name,0xffffff)
  end
  gfx.setimgdim(3,-1,-1)
  gfx.setimgdim(3,height*16,width*math.ceil((last-first+1)/16))
  gfx.dest=3
  gfx.a,gfx.mode=1,4
  for i=first,last do
    local col,row=(i-first)%16,(i-first)//16
    local u,v=col*width,row*height
    gfx.transformblit(0,col*height,row*width,height,width,2,2,
      {u+width,v, u+width,v+height, u,v, u,v+height})
  end
  gfx.mode=0
  gfx.dest=dest
end
local function transport(state)
  if state & 2 ~= 0 then return "PAUSED",C.pause end
  if state & 4 ~= 0 then return "RECORDING",C.rec end
  if state & 1 ~= 0 then return "PLAYBACK",C.play end
  return "STOP",C.stop
end
local function clock(seconds)
  local sign = seconds<0 and "−" or ""
  local s=math.floor(math.abs(seconds))
  return sign..string.format("%02d:%02d:%02d",s//3600,(s//60)%60,s%60)
end
-- RECORD_FORMAT is a base64-encoded sink configuration. Only the first
-- five decoded bytes are needed: four for the encoder and one for bit depth.
local function bytesPerSample(config)
  local alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  local prefix,buffer,bits="",0,0
  for i=1,math.min(#config,8) do
    local digit=alphabet:find(config:sub(i,i),1,true)
    if not digit then break end
    buffer=(buffer << 6) | (digit-1)
    bits=bits+6
    if bits>=8 then
      bits=bits-8
      prefix=prefix..string.char((buffer >> bits) & 255)
      buffer=buffer & ((1 << bits)-1)
    end
  end
  local sink=prefix:sub(1,4)
  if sink~="evaw" and sink~="ffia" then return nil end
  local depth=prefix:byte(5) or 24
  if sink=="evaw" and depth==33 then return 4 end -- 32-bit integer WAV
  if depth==8 or depth==16 or depth==24 or depth==32 or depth==64 then
    return depth//8
  end
end
local function recordingChannels(track)
  if r.GetMediaTrackInfo_Value(track,"I_RECARM")==0 then return 0 end
  local mode=r.GetMediaTrackInfo_Value(track,"I_RECMODE")
  if mode==1 or mode==3 then return 2 end
  if mode==5 or mode==6 then return 1 end
  if mode==10 or mode==11 then return r.GetMediaTrackInfo_Value(track,"I_NCHAN") end
  if mode==2 or mode==4 or mode==7 or mode==8 or mode==9 or mode==16 then return 0 end
  if mode~=0 then return nil end
  local src=math.floor(r.GetMediaTrackInfo_Value(track,"I_RECINPUT"))
  if src<0 or src & 4096~=0 then return 0 end
  if src & 2048~=0 then return r.GetMediaTrackInfo_Value(track,"I_NCHAN") end
  return src & 1024~=0 and 2 or 1
end
local function diskTimeLeft()
  local channels=0
  for i=0,r.CountTracks(project)-1 do
    local count=recordingChannels(r.GetTrack(project,i))
    if not count then return "Check rec mode" end
    channels=channels+count
  end
  if channels==0 then return "No armed audio" end
  local _,secondary=r.GetSetProjectInfo_String(project,"RECORD_PATH_SECONDARY","",false)
  if secondary~="" then return "Multiple paths" end
  local _,config=r.GetSetProjectInfo_String(project,"RECORD_FORMAT","",false)
  local bytes=bytesPerSample(config)
  if not bytes then return "Unknown rate" end
  local ok,srate=r.GetAudioDeviceInfo("SRATE")
  local rate=ok and tonumber(srate)
  if not rate or rate<=0 then
    if r.GetSetProjectInfo(project,"PROJECT_SRATE_USE",0,false)==0 then return "No sample rate" end
    rate=r.GetSetProjectInfo(project,"PROJECT_SRATE",0,false)
    if rate<=0 then return "No sample rate" end
  end
  local freeMB=r.GetFreeDiskSpaceForRecordPath(project,0)
  if freeMB<0 then return "Disk unavailable" end
  return "≈ "..clock(freeMB*1048576/(channels*rate*bytes))
end
local timeLeft,nextDiskCheck="—",0
local function flatHeader(w,h,title,position)
  local fields={
    {caption="TRANSPORT",short="",value=title},
    {caption="REC TIME LEFT:",short="REC LEFT",value=timeLeft},
    {caption="PROJECT POSITION",short="POS",value=position}
  }
  local pad,gap=px(w>=px(650) and 18 or 8),px(6)
  local available=w-2*pad-2*gap
  local valueSize=math.max(9,math.min(19,math.floor(h/displayScale)-5))
  local total
  -- Fit the full labels first, then shorter labels, then just the values.
  for attempt=1,4 do
    total=0
    for i,field in ipairs(fields) do
      field.label=attempt==1 and field.caption or attempt==2 and field.short or ""
      field.labelSize=math.min(11,valueSize)
      field.valueSize=i==2 and math.max(9,valueSize-2) or valueSize
      font(field.labelSize,true)
      field.labelW,field.labelH=gfx.measurestr(field.label)
      font(field.valueSize,true)
      field.valueW,field.valueH=gfx.measurestr(field.value)
      field.sep=field.label=="" and 0 or gap
      field.width=field.labelW+field.sep+field.valueW
      total=total+field.width
    end
    if total<=available then break end
    if attempt==3 then valueSize=9 end
  end
  if total>available then
    for _,field in ipairs(fields) do
      font(field.valueSize,true)
      field.value=cropped(field.value,math.floor(available*field.width/total))
      field.width=gfx.measurestr(field.value)
    end
  end
  local right=w-pad-fields[3].width
  local positions={pad,(pad+fields[1].width+right-fields[2].width)//2,right}
  for i,field in ipairs(fields) do
    local x=positions[i]
    if field.label~="" then
      font(field.labelSize,true)
      label(x,(h-field.labelH)//2,field.label,C.text)
    end
    font(field.valueSize,true)
    label(x+field.labelW+field.sep,(h-field.valueH)//2,field.value,C.text)
  end
end
local function header(w,h,state)
  local title,c=transport(state)
  rect(0,0,w,h,c)
  local running=state & 2 == 0 and state & 5 ~= 0
  local pos=running and r.GetPlayPosition2Ex(project) or r.GetCursorPositionEx(project)
  local tm=r.format_timestr_pos(pos,"",0)
  if h<px(54) or w<px(315) then
    flatHeader(w,h,title,tm)
    return
  end
  local pad=px(w>=px(650) and 20 or 8)
  local fieldWidth=w/3
  local logicalW,logicalH=w/displayScale,h/displayScale
  local size=math.max(12,math.min(45,math.floor(logicalH*0.56),math.floor(logicalW/18)))
  local function field(column,caption,value,valueSize)
    local x=column*fieldWidth
    font(w>=px(550) and 12 or 10,true)
    local captionWidth,captionHeight=gfx.measurestr(caption)
    local captionTop=math.floor(h*0.10)
    local captionLeft=x+pad
    if column==1 then captionLeft=x+(fieldWidth-captionWidth)/2
    elseif column==2 then captionLeft=w-pad-captionWidth end
    label(captionLeft,captionTop,caption,C.text)
    font(valueSize,true)
    local width=gfx.measurestr(value)
    local maxWidth=fieldWidth-2*pad
    if width>maxWidth then
      font(math.max(8,math.floor(valueSize*maxWidth/width)),true)
      value=cropped(value,maxWidth)
      width=gfx.measurestr(value)
    end
    local _,valueHeight=gfx.measurestr(value)
    local valueTop=captionTop+captionHeight
    local left=x+pad
    if column==1 then left=x+(fieldWidth-width)/2
    elseif column==2 then left=w-pad-width end
    label(left,valueTop+math.max(0,(h-valueTop-valueHeight)//2),value,C.text)
  end
  field(0,"TRANSPORT",title,size)
  field(1,"REC TIME LEFT:",timeLeft,math.max(12,math.floor(size*0.60)))
  field(2,"PROJECT POSITION",tm,size)
end

-- Digital Peak expands the headroom region. Other scales use linear dB.
local function expandedDB(db)
  if db>=-18 then return (db+18)/36+0.5 end
  if db>=-36 then return (db+36)/60+0.2 end
  return (db+60)/120
end
local function meterFraction(db)
  if db<=floorDB then return 0 end
  if db>=ceilingDB then return 1 end
  if mode==1 then
    local lower,upper=expandedDB(floorDB),expandedDB(ceilingDB)
    return (expandedDB(db)-lower)/(upper-lower)
  end
  return (db-floorDB)/(ceilingDB-floorDB)
end
local function meterDB(fraction)
  if mode~=1 then return floorDB+fraction*(ceilingDB-floorDB) end
  local lower,upper=expandedDB(floorDB),expandedDB(ceilingDB)
  local mapped=lower+fraction*(upper-lower)
  if mapped>=0.5 then return (mapped-0.5)*36-18 end
  if mapped>=0.2 then return (mapped-0.2)*60-36 end
  return mapped*120-60
end
local function meterRow(db,height)
  return math.min(height-1,height-math.floor(meterFraction(db)*height))
end
local stops={
  {-60,0x309368}, {-24,0x63c97d}, {-18,0x92d276},
  {-9,0xead65e}, {-6,0xffcc50}, {-3,0xff874b}
}
local gradientDirty=true
local gradientWidth,gradientImage=0,4
local gradientCache,gradientDisplayScale={},nil
local gradientClock=0
local function firstMinorDB()
  return math.min(-10,ceilingDB//10*10)
end
local function cacheGradient(width,height)
  if gradientDirty or gradientDisplayScale~=displayScale then
    gradientDirty,gradientDisplayScale=false,displayScale
    gradientCache={}
  end
  gradientClock=gradientClock+1
  local oldest=1
  for i,entry in ipairs(gradientCache) do
    if entry.width==width and entry.height==height then
      entry.used=gradientClock
      gradientWidth,gradientImage=width,3+i
      return
    end
    if entry.used<gradientCache[oldest].used then oldest=i end
  end
  local slot=#gradientCache<16 and #gradientCache+1 or oldest
  gradientCache[slot]={width=width,height=height,used=gradientClock}
  gradientWidth,gradientImage=width,3+slot
  local dest=gfx.dest
  gfx.setimgdim(gradientImage,-1,-1)
  gfx.setimgdim(gradientImage,width*2,height)
  gfx.dest=gradientImage
  -- Keep the filled and unfilled strips side by side, with the ticks baked in.
  rect(width,0,width,height,C.well)
  for y=0,height-1 do
    local db=meterDB(1-y/math.max(1,height-1))
    local index=2
    while index<#stops and db>stops[index][1] do index=index+1 end
    local lo,hi=stops[index-1],stops[index]
    local mix=math.max(0,math.min(1,(db-lo[1])/(hi[1]-lo[1])))
    local function component(shift)
      local a,b=(lo[2] >> shift) & 255,(hi[2] >> shift) & 255
      return (a+(b-a)*mix)/255
    end
    if db>=0 then color(C.clip) else gfx.set(component(16),component(8),component(0),1) end
    gfx.rect(0,y,width,1,1)
  end
  local tickWidth=math.min(px(5),math.max(2,width//4))
  if not showHistory then
    for db=firstMinorDB(),floorDB,-10 do
      local y=meterRow(db,height)
      rect(width*2-tickWidth,y,tickWidth,1,0x575757)
      gfx.set(0,0,0,0.32)
      gfx.rect(width-tickWidth,y,tickWidth,1,1)
    end
  end
  gfx.dest=dest
end
local function dbText(db,precise,showBelowFloor)
  if db==-math.huge then return "−∞" end
  if not precise and not showBelowFloor and db<floorDB then return "‹"..tostring(floorDB):gsub("-","−") end
  local value=string.format(precise and "%.1f" or "%.0f",db)
  if tonumber(value)==0 then return precise and "0.0" or "0" end
  return (value:gsub("-","−"))
end
local function sample(m,peak)
  local p=peak or m.raw or 0
  local db=p>0 and 20*math.log(p,10) or -math.huge
  if peak then
    m.hold=math.max(m.hold,db)
    m.clip=m.clip or p>=1
    m.raw=peak
  end
  m.current=db
  local previous=m.signal or 0
  local mix=p>=previous and attackMix or releaseMix
  m.signal=mix==1 and p or previous+(p-previous)*mix
  m.display=m.signal==p and db or (m.signal>0 and 20*math.log(m.signal,10) or -math.huge)
end
local function clearPeak(t)
  t.mem.hold,t.mem.clip=-math.huge,false
  if source=="post" and r.ValidatePtr2(project,t.ptr,"MediaTrack*") then
    if t.lanes==1 then
      r.Track_GetPeakHoldDB(t.ptr,0,true)
      r.Track_GetPeakHoldDB(t.ptr,1,true)
    else
      r.Track_GetPeakHoldDB(t.ptr,t.lane-1,true)
    end
  end
end
local function scale(left,mt,mb,compact,localTicks)
  local spacing=px(localTicks and 12 or (compact and 14 or 15))
  local height=mb-mt
  local bottom=mb-1
  local lastY=mt-spacing
  font(compact and 10 or 11)
  if localTicks then
    for db=firstMinorDB(),floorDB,-10 do
      rect(left-px(3),mt+meterRow(db,height),px(2),1,0x606060)
    end
  end
  local function tick(db,y)
    local value=dbText(db,false)
    local width,height=gfx.measurestr(value)
    label(left-px(localTicks and 6 or 9)-width,y-height//2,value,C.secondary)
    rect(left-px(localTicks and 5 or 6),y,px(4),1,C.dim)
    lastY=y
  end
  tick(ceilingDB,mt)
  local lowestIntermediate=floorDB==-60 and ceilingDB==0 and -30 or floorDB+1
  for db=(ceilingDB-1)//6*6,lowestIntermediate,-6 do
    local y=mt+meterRow(db,height)
    if y-lastY>=spacing and bottom-y>=spacing then tick(db,y) end
  end
  if bottom-lastY>=spacing then tick(floorDB,bottom) end
end
local title="FOH | Live Meters"
local dockState=math.tointeger(tonumber(r.GetExtState(settings,"dockState")) or 0) or 0
local nextPinCheck=0
local canAttachPin=r.GetOS():match("Win") or onMac
canAttachPin=canAttachPin and r.JS_Window_AttachTopmostPin and r.JS_Window_Find
local function syncDock(now)
  local state=gfx.dock(-1)
  if state~=dockState then
    dockState=state
    r.SetExtState(settings,"dockState",tostring(state),true)
    nextPinCheck=0
  end
  if canAttachPin and state & 1 == 0 and now>=nextPinCheck then
    local window=r.JS_Window_Find(title,true)
    if window then r.JS_Window_AttachTopmostPin(window) end
    nextPinCheck=window and math.huge or now+1
  end
end
local function toggleDock()
  gfx.dock(gfx.dock(-1) ~ 1)
end
local function stopLiveInput()
  if inputSession>0 then r.FOH_InputStop(inputSession) end
  inputSession,inputArray,lastInputUpdate=0,nil,-math.huge
  inputFresh=false
end
local function startLiveInput()
  inputSession=r.FOH_InputStart(1)
  if inputSession<=0 then return false end
  inputArray=r.new_array(2*historyCapacity+1)
  return true
end
local function isPlayback(state)
  return state & 3 ~= 0 and state & 4 == 0
end
local function syncMeasurementSource(state,now)
  local selected=meterSource==2 and "post" or (isPlayback(state) and "media" or "input")
  if source~=selected then
    source=selected
    for _,track in ipairs(tracks) do
      local m=newMeter()
      m.input,m.lanes=track.input,track.lanes
      track.mem,history[track.key]=m,m
    end
  end
  if source=="input" and hasNativeInput then
    if inputSession==0 and now>=nextInputStart then
      nextInputStart=now+1
      startLiveInput()
    end
  elseif inputSession>0 then
    stopLiveInput()
    nextInputStart=0
  end
end
local function stopPlayback()
  for _,playback in pairs(playbackTracks) do r.DestroyAudioAccessor(playback.accessor) end
  playbackTracks={}
  playbackTick,playbackStart,playbackTime=nil,nil,nil
  playbackSamples,playbackPeaks=nil,nil
end
local function syncPlaybackPosition(state,now)
  if source~="media" then
    if playbackTick then stopPlayback() end
    return
  end
  if not playbackSamples then
    local _,rate=r.GetAudioDeviceInfo("SRATE")
    playbackRate=math.tointeger(tonumber(rate)) or 48000
    if playbackRate<100 or playbackRate>768000 then playbackRate=48000 end
    playbackSamples=r.new_array(math.ceil(playbackRate*20/historyRate)*2)
    playbackPeaks=r.new_array(40)
  end
  playbackFrame=playbackFrame+1
  playbackEdit=r.GetProjectStateChangeCount(project)
  if playbackTick and state & 2 ~= 0 then
    playbackTime=now
    return
  end
  local tick=math.floor(r.GetPlayPositionEx(project)*historyRate)
  local maxAdvance=(now-(playbackTime or now))*historyRate*math.max(1,r.Master_GetPlayRate(project))+10
  if not playbackTick or tick<playbackTick-1 or tick-playbackTick>maxAdvance then
    playbackStart=tick
    playbackEpoch=playbackEpoch+1
  end
  playbackTick=math.max(tick,playbackStart)
  playbackTime=now
end

local function reducePlayback(first,bins,channels)
  local phase=(first*playbackRate)%historyRate
  if r.FOH_ReducePlayback then
    return r.FOH_ReducePlayback(playbackRate,phase,channels,bins,playbackSamples,playbackPeaks)==bins
  end
  local nextSample=1
  for i=1,bins do
    local limit=((phase+i*playbackRate)//historyRate)*channels
    local lo,hi=math.huge,-math.huge
    while nextSample<=limit do
      local v=playbackSamples[nextSample]
      if v<lo then lo=v end
      if v>hi then hi=v end
      nextSample=nextSample+1
    end
    playbackPeaks[2*i-1],playbackPeaks[2*i]=lo,hi
  end
  return true
end

local function playbackMediaSpans(track)
  local spans={}
  for i=0,r.CountTrackMediaItems(track)-1 do
    local item=r.GetTrackMediaItem(track,i)
    local start=r.GetMediaItemInfo_Value(item,"D_POSITION")
    local length=r.GetMediaItemInfo_Value(item,"D_LENGTH")
    local first=math.floor(start*playbackRate+0.5)
    local limit=math.floor((start+length)*playbackRate+0.5)
    if first<limit and r.GetMediaItemInfo_Value(item,"B_MUTE")==0 then
      spans[#spans+1]={first=first,limit=limit}
    end
  end
  table.sort(spans,function(a,b) return a.first<b.first end)
  local merged={}
  for _,span in ipairs(spans) do
    local previous=merged[#merged]
    if previous and span.first<=previous.limit then
      previous.limit=math.max(previous.limit,span.limit)
    else
      merged[#merged+1]=span
    end
  end
  return merged
end

local function readPlaybackSamples(p,first,limit,channels)
  local spans=p.spans
  local lo,hi=1,#spans+1
  while lo<hi do
    local middle=(lo+hi)//2
    if spans[middle].limit<=first then lo=middle+1 else hi=middle end
  end
  if not spans[lo] or spans[lo].first>=limit then return 0 end

  local frames=limit-first
  playbackSamples.clear(0,1,frames*channels)
  local status=r.GetAudioAccessorSamples(p.accessor,playbackRate,channels,first/playbackRate,frames,playbackSamples)
  if status~=1 then return status end

  -- Clip accessor reads to the media boundaries. A block can straddle a
  -- trimmed item and still contain source samples from beyond the trim.
  local cursor=first
  for i=lo,#spans do
    local span=spans[i]
    if span.first>=limit then break end
    if span.first>cursor then
      playbackSamples.clear(0,(cursor-first)*channels+1,(span.first-cursor)*channels)
    end
    cursor=span.limit
    if cursor>=limit then return status end
  end
  playbackSamples.clear(0,(cursor-first)*channels+1,(limit-cursor)*channels)
  return status
end

local function collectPlayback(p,finish)
  p.frame=playbackFrame
  for lane=1,p.lanes do p.peaks[lane]=nil end
  if finish<=p.next then return end

  -- Keep one accessor read per track per redraw, even for wide channel groups.
  local channels=math.max(2,p.lanes)
  local capacity=1048576
  local maxBins=math.min(20,capacity//(channels*math.ceil(playbackRate/historyRate)))
  local first=math.max(p.next,finish-maxBins)
  if first>p.next then p.first=first end
  local startFrame=(first*playbackRate)//historyRate
  local endFrame=(finish*playbackRate)//historyRate
  local samples=(endFrame-startFrame)*channels
  local allocated=playbackSamples.get_alloc()
  if samples>allocated then
    playbackSamples=r.new_array(math.min(capacity,math.max(samples,2*allocated)))
  end
  local status=readPlaybackSamples(p,startFrame,endFrame,channels)
  if status==1 and p.lanes==1 and not reducePlayback(first,finish-first,channels) then status=-1 end

  for lane=1,p.lanes do
    local extrema,peak=p.extrema[lane],0
    local sampleStart=0
    for tick=first,finish-1 do
      local lo,hi=0,0
      if status==1 and p.lanes==1 then
        local src=(tick-first)*2+1
        lo,hi=playbackPeaks[src],playbackPeaks[src+1]
      elseif status==1 then
        local sampleEnd=((tick+1)*playbackRate//historyRate-startFrame)*channels
        lo,hi=math.huge,-math.huge
        for i=sampleStart+lane,sampleEnd,channels do
          local value=playbackSamples[i]
          if value<lo then lo=value end
          if value>hi then hi=value end
        end
        sampleStart=sampleEnd
      elseif status~=0 then
        lo,hi=1,-1
      end
      local dst=tick%historyCapacity*2+1
      extrema[dst],extrema[dst+1]=lo,hi
      if lo<=hi then peak=math.max(peak,-lo,hi) end
    end
    p.peaks[lane]=peak
  end
  p.next=finish
end

local function readPlaybackHistory(track,columns)
  if not playbackTick or not r.ValidatePtr2(project,track.ptr,"MediaTrack*") then return 0,0 end
  local p=playbackTracks[track.id]
  if p and (p.track~=track.ptr or p.lanes~=track.lanes) then
    r.DestroyAudioAccessor(p.accessor)
    playbackTracks[track.id],p=nil,nil
  end
  if not p then
    if r.CountTrackMediaItems(track.ptr)==0 then return 0,0 end
    local accessor=r.CreateTrackAudioAccessor(track.ptr)
    if not accessor then return 0,0 end
    p={track=track.ptr,accessor=accessor,extrema={},peaks={},lanes=track.lanes,
      edit=playbackEdit,spans=playbackMediaSpans(track.ptr)}
    for lane=1,p.lanes do p.extrema[lane]={} end
    playbackTracks[track.id]=p
  elseif p.edit~=playbackEdit then
    p.edit=playbackEdit
    if r.AudioAccessorValidateState(p.accessor) then p.epoch=nil end
    p.spans=playbackMediaSpans(track.ptr)
  end
  if p.epoch~=playbackEpoch then
    p.epoch,p.first,p.next=playbackEpoch,playbackTick,playbackTick
  end
  local finish=playbackTick
  if p.frame~=playbackFrame then collectPlayback(p,finish) end
  local extrema=p.extrema[track.lane]
  local oldest=math.max(p.first,finish-historyLength)
  for column=0,columns-1 do
    local lo,hi=math.huge,-math.huge
    local first=math.max(oldest,finish-historyLength+column*historyLength//columns)
    local limit=finish-historyLength+(column+1)*historyLength//columns
    for tick=first,limit-1 do
      local i=tick%historyCapacity*2+1
      local minimum,maximum=extrema[i],extrema[i+1]
      if minimum<=maximum then
        if minimum<lo then lo=minimum end
        if maximum>hi then hi=maximum end
      end
    end
    plotPeaks[2*column+1],plotPeaks[2*column+2]=lo<=hi and lo or 1,lo<=hi and hi or -1
  end
  return columns,p.peaks[track.lane]
end

local function readPostFader(track,columns)
  if not r.ValidatePtr2(project,track.ptr,"MediaTrack*") then return 0,0 end
  local peak=math.max(0,r.Track_GetPeakInfo(track.ptr,track.lane-1))
  if track.lanes==1 then peak=math.max(peak,r.Track_GetPeakInfo(track.ptr,1)) end
  if not showHistory then return 0,peak end

  local m=track.mem
  local timeline=m.postHistory
  if not timeline then
    timeline={}
    m.postHistory=timeline
    m.postFirst,m.postLast=postTick,postTick-1
  end
  -- REAPER supplies meter readings once per UI frame in this mode.
  local from=math.max(m.postLast+1,postTick-19)
  if from>m.postLast+1 then m.postFirst=from end
  for tick=from,postTick do timeline[tick%historyCapacity+1]=peak end
  if postTick==m.postLast then
    local slot=postTick%historyCapacity+1
    timeline[slot]=math.max(timeline[slot],peak)
  end
  m.postLast=postTick
  if columns==0 then return 0,peak end
  local start=postTick-historyLength+1
  local oldest=math.max(start,m.postFirst)
  for column=0,columns-1 do
    local maximum=0
    local first=math.max(oldest,start+column*historyLength//columns)
    local limit=start+(column+1)*historyLength//columns
    for tick=first,limit-1 do maximum=math.max(maximum,timeline[tick%historyCapacity+1]) end
    plotPeaks[2*column+1],plotPeaks[2*column+2]=-maximum,maximum
  end
  return columns,peak
end

local function updateTrackMeter(track,columns)
  local m=track.mem
  local count,peak,array
  if source=="post" then
    count,peak=readPostFader(track,columns)
    array=plotPeaks
  elseif source=="media" then
    count,peak=readPlaybackHistory(track,columns)
    array=plotPeaks
  else
    count,peak=0,0
    if inputSession>0 and track.input and inputFresh then
      local cursor=r.FOH_InputReadMeterSpan(inputSession,track.input,1,columns,m.cursor or 0,
        historySeconds,inputArray)
      if cursor>0 then
        m.cursor=cursor
        local latest=inputArray[columns*2+1]
        count,peak,array=columns,latest>=0 and latest or nil,inputArray
      end
    end
  end
  sample(m,peak)
  if count==columns then return array end
end
local function updateHiddenMeters(first,last)
  for i=1,first-1 do updateTrackMeter(tracks[i],0) end
  for i=last+1,#tracks do updateTrackMeter(tracks[i],0) end
end

local rowOffset=0
local function setHistoryView(enabled)
  if showHistory==enabled then return end
  showHistory=enabled
  nextInputStart=0
  gradientDirty=true
  rowOffset=0
  if source=="post" then
    for _,track in ipairs(tracks) do track.mem.postHistory=nil end
  end
end
local function windowMenu()
  gfx.x,gfx.y=gfx.mouse_x,gfx.mouse_y
  local dock=dockState & 1 == 0 and "Dock in REAPER" or "Undock window"
  local modeMenu=showHistory and "|Meters only|!Meters + history" or "|!Meters only|Meters + history"
  local choice=gfx.showmenu(dock..modeMenu)
  if choice==1 then toggleDock() return end
  if choice==0 or (choice==3)==showHistory then return end
  setHistoryView(choice==3)
  r.SetExtState(settings,"showHistory",showHistory and "1" or "0",true)
  notifyPreferences()
end
local revision=r.GetExtState(settings,"settingsRevision")
local function syncPreferences()
  local current=r.GetExtState(settings,"settingsRevision")
  if current==revision then return end
  revision=current
  local p=readPreferences()
  setHistoryView(p.showHistory==1)
  local fit=p.fitAll==1
  if fitAll~=fit then fitAll,rowOffset=fit,0 end
  if floorDB~=p.meterMin or ceilingDB~=p.meterMax or mode~=p.meterMode then
    mode,floorDB,ceilingDB=p.meterMode,p.meterMin,p.meterMax
    gradientDirty=true
  end
  attack,release,meterSource=p.meterAttack,p.meterRelease,p.meterSource
  historySeconds=p.historySeconds
  historySmoothing=p.historySmoothing==1
  historyLength=historyRate*historySeconds
end
local settingsAction,inlineSettings
local function openSettings()
  if r.GetExtState(settings,"settingsWindowOpen")=="1" then
    if r.JS_Window_Find and r.JS_Window_SetFocus then
      local window=r.JS_Window_Find(settingsTitle,true)
      if window then r.JS_Window_SetFocus(window) end
    end
    return
  end
  if settingsAction==nil then
    local path=scriptFolder and scriptFolder.."FOH_Meter_Settings.lua"
    settingsAction=path and r.file_exists(path) and r.AddRemoveReaScript(true,0,path,true) or 0
  end
  if settingsAction>0 then
    r.Main_OnCommand(settingsAction,0)
    return
  end
  inlineSettings=settingsView()
end
local function settingsButton(w,h,clicked)
  local width,height=px(78),px(20)
  local x,y=w-width-px(8),h-height-px(3)
  if x<0 or y<0 then return end
  local mx,my=gfx.mouse_x,gfx.mouse_y
  local hover=mx>=x and mx<x+width and my>=y and my<y+height
  rect(x,y,width,height,hover and 0x555555 or 0x3b3b3b)
  font(11)
  local tw,th=gfx.measurestr("Settings")
  label(x+(width-tw)//2,y+(height-th)//2,"Settings",C.text)
  if clicked and hover then openSettings() end
end
local function scrollRows(rows,visibleRows)
  local wheel=gfx.mouse_wheel
  if math.abs(wheel)>=120 then
    local steps=math.modf(wheel/120)
    rowOffset=rowOffset-steps
    gfx.mouse_wheel=wheel-steps*120
  end
  rowOffset=math.max(0,math.min(rowOffset,rows-visibleRows))
end
local function paintMeter(m,x,top,width,height)
  local filled=math.floor(meterFraction(m.display or m.current)*height)
  local empty=height-filled
  gfx.a,gfx.mode=1,6
  if empty>0 then
    gfx.blit(gradientImage,1,0,gradientWidth*2-width,0,width,empty,x,top,width,empty)
  end
  if filled>0 then
    gfx.blit(gradientImage,1,0,gradientWidth-width,empty,width,filled,x,top+empty,width,filled)
  end
  gfx.mode=0
  if m.hold>floorDB then
    rect(x,top+meterRow(m.hold,height),width,1,C.text)
  end
end
local function resetPeaks(t)
  if not t then return end
  if gfx.mouse_cap & 16 ~= 0 then
    for _,track in ipairs(tracks) do clearPeak(track) end
  else
    clearPeak(t)
  end
end
local historyGreen=0x54a47d
local historyTops,historyBottoms,historyColors={},{},{}
local function paintSmoothedHistory(x,width,columns)
  local softenBy=px(2)
  local first=1
  while first<=columns do
    local shade=historyColors[first]
    local last=first
    if shade==historyGreen then
      while last<columns and historyColors[last+1]==historyGreen do last=last+1 end
    end
    local left=x+width*(first-1)//columns
    local right=x+width*last//columns
    if shade==historyGreen and first<last then
      -- Interpolate only inside a continuous, unclipped run. Keep its
      -- endpoints and local peaks, rounding small dips in the drawn outline.
      local prevX=left+(x+width*first//columns-left)//2
      local prevTop,prevBottom=historyTops[first],historyBottoms[first]
      local flatStart=left
      color(shade)
      for i=first+1,last do
        local columnLeft=x+width*(i-1)//columns
        local columnRight=x+width*i//columns
        local mid=columnLeft+(columnRight-columnLeft)//2
        local top,bottom=historyTops[i],historyBottoms[i]
        if i<last then
          local meanTop=(historyTops[i-1]+2*top+historyTops[i+1]+2)//4
          local meanBottom=(historyBottoms[i-1]+2*bottom+historyBottoms[i+1]+2)//4
          top=math.min(top,math.max(top-softenBy,meanTop))
          bottom=math.max(bottom,math.min(bottom+softenBy,meanBottom))
        end
        if prevTop~=top or prevBottom~=bottom then
          if flatStart<prevX then
            gfx.rect(flatStart,prevTop,prevX-flatStart,prevBottom-prevTop+1,1)
          end
          gfx.triangle(prevX,prevTop,mid,top,mid,bottom+1,prevX,prevBottom+1)
          flatStart=mid
        end
        prevX,prevTop,prevBottom=mid,top,bottom
      end
      gfx.rect(flatStart,prevTop,right-flatStart,prevBottom-prevTop+1,1)
    elseif shade then
      local top,bottom=historyTops[first],historyBottoms[first]
      rect(left,top,right-left,bottom-top+1,shade)
    end
    first=last+1
  end
end
local function paintSignalHistory(track,x,y,width,height,columns,array)
  rect(x,y,width,height,0x191919)
  local center=y+height//2
  rect(x,center,width,1,0x666666)
  if not array then
    if source=="input" and inputSession>0 and height>=px(24) and width>=px(28) then
      font(10)
      local message=cropped(track.input and "Waiting for input" or "No hardware input",width-px(6))
      label(x+(width-gfx.measurestr(message))//2,center+px(4),message,C.dim)
    end
    return
  end
  local radius=math.max(0,height//2-px(2))
  local function signalY(sample)
    local magnitude=math.abs(sample)
    if magnitude<=0 then return center end
    local offset=math.max(magnitude>=1 and 1 or 0,math.floor(meterFraction(20*math.log(magnitude,10))*radius+0.5))
    return math.max(y,math.min(y+height-1,sample>0 and center-offset or center+offset))
  end
  local left,top,bottom,shade=0,nil,nil,nil
  for column=1,columns+1 do
    local newTop,newBottom,newShade
    if column<=columns then
      local minimum,maximum=array[2*column-1],array[2*column]
      if minimum<=maximum then
        newTop,newBottom=signalY(maximum),signalY(minimum)
        if newTop==center and newBottom==center then
          newTop,newBottom=nil,nil
        else
          newShade=(minimum<=-1 or maximum>=1) and C.clip or historyGreen
        end
      end
    end
    if historySmoothing then
      historyTops[column],historyBottoms[column],historyColors[column]=newTop,newBottom,newShade
    elseif newTop~=top or newBottom~=bottom or newShade~=shade then
      local right=width*(column-1)//columns
      if top then rect(x+left,top,right-left,bottom-top+1,shade) end
      left,top,bottom,shade=right,newTop,newBottom,newShade
    end
  end
  if historySmoothing then paintSmoothedHistory(x,width,columns) end
end
local fittedGrid
local function fitColumns(w,h,gap,pitch,rowPitch,laneWidth)
  if fittedGrid and fittedGrid.w==w and fittedGrid.h==h and fittedGrid.gap==gap
      and fittedGrid.pitch==pitch and fittedGrid.rowPitch==rowPitch
      and fittedGrid.laneWidth==laneWidth
      and fittedGrid.revision==layoutRevision then return fittedGrid.cols end
  local cols,best=1,-math.huge
  for candidate=1,math.min(#groups,math.max(1,w)) do
    local widest,totalHeight,minHeight,wideEnough=0,0,0,true
    for first=1,#groups,candidate do
      local last=math.min(first+candidate-1,#groups)
      local ideal,maxLanes=gap*(last-first),1
      for i=first,last do
        ideal=ideal+math.max(pitch,groups[i].lanes*laneWidth)
        maxLanes=math.max(maxLanes,groups[i].lanes)
      end
      local narrowest=groups[last].last-groups[first].first+1
      if narrowest>w then wideEnough=false end
      widest=math.max(widest,ideal)
      totalHeight=totalHeight+rowPitch+(showHistory and px(24)*(maxLanes-1) or 0)
      minHeight=minHeight+(showHistory and maxLanes+1 or 1)
    end
    local score=math.min(w/widest,h/totalHeight,1)
    if not wideEnough or minHeight>h then score=score-1 end
    if score>=best then cols,best=candidate,score end
  end
  fittedGrid={w=w,h=h,gap=gap,pitch=pitch,rowPitch=rowPitch,laneWidth=laneWidth,revision=layoutRevision,cols=cols}
  return cols
end

local function meterRows(w,h,gap,pitch,rowPitch,minRowH,maxRowH,laneWidth)
  local cols=fitAll and fitColumns(w,h,gap,pitch,rowPitch,laneWidth) or
    math.min(#groups,math.max(1,(w+gap)//(pitch+gap)))
  local rows={}
  local nextGroup,totalMinimum,totalIdeal=1,0,0
  while nextGroup<=#groups do
    local first,last,maxLanes,pixels=nextGroup,nextGroup-1,1,0
    while last<#groups and last-first+1<cols do
      local lanes=groups[last+1].lanes
      if last>=first and pixels+lanes>w then break end
      last=last+1
      pixels=pixels+lanes
      maxLanes=math.max(maxLanes,lanes)
    end
    local minimum=showHistory and maxLanes+1 or 1
    local ideal=rowPitch+(showHistory and px(24)*(maxLanes-1) or 0)
    rows[#rows+1]={first=first,last=last,channels=pixels,maxLanes=maxLanes,minimum=minimum,ideal=ideal}
    totalMinimum,totalIdeal=totalMinimum+minimum,totalIdeal+ideal
    nextGroup=last+1
  end
  local visible=fitAll and #rows or math.min(#rows,math.max(1,h//minRowH))
  scrollRows(#rows,visible)
  local first,last=rowOffset+1,rowOffset+visible
  local y,extraUsed=0,0
  local freeHeight=h-totalMinimum
  local budget=math.max(0,showHistory and math.min(freeHeight,totalIdeal-totalMinimum) or freeHeight)
  for i=first,last do
    local row=rows[i]
    local rowH=math.min(maxRowH,h//visible)
    if fitAll then
      local flex=row.ideal-row.minimum
      local totalFlex=math.max(1,totalIdeal-totalMinimum)
      local extra=(extraUsed+flex)*budget//totalFlex-extraUsed*budget//totalFlex
      rowH=math.min(h-y,row.minimum+extra)
      extraUsed=extraUsed+flex
    end
    row.y,row.height=y,rowH
    y=y+rowH
  end
  return rows,first,last,cols
end

local function sizeRow(row,w,cols,gap,maxCell,laneWidth)
  local count=row.last-row.first+1
  gap=math.min(gap,math.max(0,(w-row.channels)//math.max(1,count-1)))
  local base=math.min(maxCell,(w-(cols-1)*gap)//cols)
  local flex=0
  for i=row.first,row.last do
    local lanes=groups[i].lanes
    flex=flex+math.max(base,lanes*laneWidth)-lanes
  end
  local extra=math.max(0,math.min(flex,w-row.channels-(count-1)*gap))
  local width=math.min(w,row.channels+extra+(count-1)*gap)
  return gap,base,extra,math.max(1,flex),width
end

local function peakReadout(m,x,y,width,height,size)
  if height<=0 or width<px(9) then return end
  font(size,true)
  local value=dbText(m.hold,true)
  local tw,th=gfx.measurestr(value)
  if tw>width then
    value=dbText(m.hold,false,true)
    tw,th=gfx.measurestr(value)
  end
  if (tw>width or th>height) and size>9 then
    font(9,true)
    value=dbText(m.hold,false,true)
    tw,th=gfx.measurestr(value)
  end
  if tw>width or th>height then return end
  local shade=m.clip and C.clip or (m.hold>=-6 and C.hot or C.secondary)
  label(x+(width-tw)//2,y+(height-th)//2,value,shade)
end

local function channelDetails(t,w,h,left)
  local right=w-px(94)
  if right<=left then return end
  font(11)
  if right-left<gfx.measurestr("…") then return end
  local detail=t.badge.."  "..t.name.."   ·   "..dbText(t.mem.current or -math.huge,true)
    .." dBFS   ·   peak "..dbText(t.mem.hold,true).." dBFS   ·   "..t.status
  detail=cropped(detail,right-left)
  local tw,th=gfx.measurestr(detail)
  label(right-tw,h-(px(24)+th)//2,detail,C.secondary)
end

local function drawHistoryPanel(w,h,head,clicked)
  local pad=fitAll and math.min(px(12),w//20) or px(12)
  local footer=fitAll and math.min(px(24),h//5) or px(24)
  local top=head+math.min(px(12),math.max(0,(h-head-footer)//12))
  local availableH=h-top-footer
  if availableH<(fitAll and 1 or px(64)) then updateHiddenMeters(1,0) return end
  local bankWidth=w-2*pad
  local rows,firstRow,lastRow,cols=meterRows(bankWidth,availableH,px(5),px(92),px(195),px(195),px(266),px(20))
  local first,last=rows[firstRow].first,rows[lastRow].last
  updateHiddenMeters(groups[first].first,groups[last].last)
  local mx,my=gfx.mouse_x,gfx.mouse_y
  local hover,resetTarget
  for ri=firstRow,lastRow do
    local row=rows[ri]
    local gap,base,extra,flex,rowWidth=sizeRow(row,bankWidth,cols,px(5),px(106),px(20))
    local x=pad+(bankWidth-rowWidth)//2
    local used=0
    local y=top+row.y
    local textFits=row.height>=row.maxLanes+px(40) and base>=px(27)
    local peakH=textFits and px(17) or 0
    local nameH=textFits and px(19) or 0
    local padding=textFits and px(8) or 0
    local remaining=row.height-peakH-nameH-padding
    local plotBudget=math.min(remaining-1,math.max(row.maxLanes,
      math.floor(remaining*(row.maxLanes==1 and 0.39 or 0.53)),remaining-px(150)))
    local meterH=remaining-plotBudget
    local historyHeight=math.min(plotBudget,math.max(px(74),row.maxLanes))
    local meterY=y+peakH
    local nameY=meterY+meterH+(textFits and px(5) or 0)
    local plotY=nameY+nameH+(textFits and px(3) or 0)
    if meterH>0 then cacheGradient(px(106),meterH) end
    for i=row.first,row.last do
      local group=groups[i]
      local lanes=group.lanes
      local grow=math.max(base,lanes*px(20))-lanes
      local width=math.min(w-x,lanes+(used+grow)*extra//flex-used*extra//flex)
      used=used+grow
      if width>0 and remaining>0 then
        local overGroup=mx>=x and mx<x+width
        local showScale=width>=px(83) and width//2>=lanes and meterH>=px(34)
        local barW=math.min(width,math.max(lanes,showScale and width//2 or width*4//5))
        local barX=x+(width-barW)//2
        local stripe=barW>=lanes*px(5) and px(1) or 0
        local plotGap=lanes>1 and historyHeight>=lanes*px(8) and px(2) or 0
        local plotSpan=math.max(0,historyHeight-(lanes-1)*plotGap)
        if showScale then scale(barX,meterY,meterY+meterH,meterH<px(140),true) end
        for lane=1,lanes do
          local t=tracks[group.first+lane-1]
          local left=barX+(lane-1)*barW//lanes
          local span=barX+lane*barW//lanes-left
          local signalY=plotY+(lane-1)*plotSpan//lanes+(lane-1)*plotGap
          local plotH=plotY+lane*plotSpan//lanes+(lane-1)*plotGap-signalY
          local columns=plotH>0 and math.min(width,historyLength) or 0
          local plot=updateTrackMeter(t,columns)
          if span>0 then
            local meterWidth=span-(lane<lanes and stripe or 0)
            paintMeter(t.mem,left,meterY,meterWidth,meterH)
            peakReadout(t.mem,left,y,span,peakH,11)
            if t.mem.clip and peakH>0 then rect(left,meterY-px(2),meterWidth,px(1),C.clip) end
            if mx>=left and mx<left+span and my>=y and my<meterY+meterH then
              hover=t
              if clicked then resetTarget=t end
            end
          end
          if overGroup and ((my>=signalY and my<signalY+plotH)
              or (lanes==1 and my>=nameY and my<nameY+nameH)) then hover=t end
          if columns>0 then
            paintSignalHistory(t,x,signalY,width,plotH,columns,plot)
            if t.channel and plotH>=px(13) and width>=px(25) then
              font(9,true)
              local tagWidth,tagHeight=gfx.measurestr(t.channel)
              if tagHeight<=plotH then
                rect(x+px(2),signalY,tagWidth+px(4),tagHeight,0x191919)
                label(x+px(4),signalY,t.channel,C.secondary)
              end
            end
          end
        end
        if nameH>0 then
          rect(x,nameY,width,nameH,C.panel)
          font(11,true)
          local numberW,numberH=gfx.measurestr(group.number)
          local badgeW=numberW+px(8)
          if group.armed then rect(x,nameY,math.min(width,badgeW),nameH,C.armed) end
          if badgeW<=width then label(x+px(4),nameY+(nameH-numberH)//2,group.number,C.text) end
          font(12)
          local room=width-badgeW-px(8)
          if room>=gfx.measurestr("…") then
            label(x+badgeW+px(4),nameY+px(2),cropped(group.name,room),C.text)
          end
        elseif group.armed then
          rect(x,y,width,1,C.armed)
        end
      else
        for lane=group.first,group.last do updateTrackMeter(tracks[lane],0) end
      end
      x=x+width+gap
    end
  end
  resetPeaks(resetTarget)
  if footer>=px(14) and w>=px(130) then
    font(11)
    local footerY=h-(px(24)+gfx.texth)//2
    local timeBase=historySeconds.."s/div"
    local timeW=gfx.measurestr(timeBase)
    local timeX=hover and pad or (w-timeW)//2
    local showTime=(not hover or w>=px(240)) and timeX+timeW<=w-px(94)
    if showTime then label(timeX,footerY,timeBase,C.secondary) end
    local sourceName=source=="post" and "POST-FADER · PEAKS" or
      (source=="media" and "PLAYBACK · PRE-FX" or (inputSession==0 and "INPUT UNAVAILABLE"))
    if hover then
      channelDetails(hover,w,h,showTime and timeX+timeW+px(12) or pad)
    elseif sourceName and w>=px(380) then
      local sourceX=w-px(94)-gfx.measurestr(sourceName)
      if sourceX>=w//2+px(32) then label(sourceX,footerY,sourceName,C.secondary) end
    end
    if not hover and lastRow-firstRow+1<#rows and w>=px(250) then
      local range=string.format("Tracks %d–%d of %d",first,last,#groups)
      label(pad,footerY,cropped(range,w//2-pad-px(32)),C.secondary)
    end
  end
end
local function drawFrame(state,clicked)
  local w,h=gfx.w,gfx.h
  local head=math.max(px(32),math.min(px(84),math.floor(h*0.13)))
  if fitAll and (w<px(130) or h<px(96)) then head=0 end
  rect(0,0,w,h,C.bg)
  if head>0 and w>=px(130) and h>=px(14) then header(w,math.min(head,h),state) end
  if not fitAll and (w<px(130) or h<head+px(68)) then updateHiddenMeters(1,0) return end
  if #groups==0 then
    if w>=px(130) and h>=head+px(28) then
      font(16)
      label(px(12),head+px(10),"No tracks in this project.",C.text)
    end
    return
  end
  if showHistory then
    drawHistoryPanel(w,h,head,clicked)
    return
  end
  local left,right=px(38),px(12)
  if fitAll and w<px(200) then left,right=math.min(px(16),w//12),w//24 end
  local bankWidth=w-left-right
  local normalPitch=px(math.max(26,9*badgeChars+4))
  local normalCols=math.max(1,bankWidth//normalPitch)
  local compact=w<px(600) or (h-head-px(54))//math.ceil(#groups/normalCols)<px(110)
  local footer=px(compact and 24 or 46)
  if fitAll then footer=math.min(footer,h//5) end
  local top=head+math.min(px(8),math.max(0,(h-head-footer)//12))
  local availableH=h-top-footer
  if availableH<1 or bankWidth<1 then updateHiddenMeters(1,0) return end
  local pitch=compact and px(math.max(18,7*badgeChars+4)) or normalPitch
  local laneWidth=px(fitAll and 26 or 20)
  local rows,firstRow,lastRow,cols=meterRows(bankWidth,availableH,px(1),pitch,px(92),
    px(compact and 52 or 86),availableH,laneWidth)
  local first,last=rows[firstRow].first,rows[lastRow].last
  updateHiddenMeters(groups[first].first,groups[last].last)
  local hover,resetTarget
  local mx,my=gfx.mouse_x,gfx.mouse_y
  local visibleRows=lastRow-firstRow+1
  local scrollable=visibleRows<#rows
  local shortest=rows[firstRow].height
  for i=firstRow+1,lastRow do shortest=math.min(shortest,rows[i].height) end
  local nameLength=math.min(px(152),px(8)*((shortest-px(57))//px(8)))
  local slot=px(18)
  local showNames=not compact and (bankWidth-cols+1)//cols>=px(24) and nameLength>=px(48)
  if showNames then cacheNames(nameLength,slot,first,last) end
  for ri=firstRow,lastRow do
    local row=rows[ri]
    local gap,base,extra,flex,rowWidth=sizeRow(row,bankWidth,cols,px(1),px(106),laneWidth)
    local x,y=left,top+row.y
    local used=0
    local rowH=row.height
    local short=rowH<px(58)
    local showBadge=rowH>=px(28)
    local showPeaks=rowH>=px(36)
    local peakH=showPeaks and px(short and 13 or (compact and 17 or 23)) or 0
    local badgeH=showBadge and px(short and 14 or (compact and 18 or 23)) or 0
    local mt,mb=y+peakH,y+rowH-badgeH
    local meterH=mb-mt
    if meterH>0 then
      cacheGradient(px(106),meterH)
      rect(left-1,y-1,rowWidth+2,rowH,C.edge)
      rect(left,y,rowWidth,peakH,C.readout)
      rect(left,mb,rowWidth,badgeH-1,C.panel)
      if not compact and showPeaks then
        font(10)
        label(px(4),y+px(1),"dBFS",C.secondary)
      end
      if left>=px(38) and meterH>=px(25) then scale(left,mt,mb,compact) end
      for i=row.first,row.last do
        local group=groups[i]
        local lanes=group.lanes
        local grow=math.max(base,lanes*laneWidth)-lanes
        local width=math.min(w-x,lanes+(used+grow)*extra//flex-used*extra//flex)
        used=used+grow
        local stripe=width>=lanes*px(5) and px(1) or 0
        for lane=1,lanes do
          local t=tracks[group.first+lane-1]
          local barX=x+(lane-1)*width//lanes
          local span=x+lane*width//lanes-barX
          updateTrackMeter(t,0)
          if span>0 then
            local barW=span-(lane<lanes and stripe or 0)
            paintMeter(t.mem,barX,mt,barW,meterH)
            peakReadout(t.mem,barX,y,span,peakH,short and 9 or (compact and 11 or 13))
            if t.mem.clip and peakH>0 then rect(barX,mt-px(2),barW,px(1),C.clip) end
            if mx>=barX and mx<barX+span and my>=y and my<y+rowH then
              hover=t
              if clicked and my<mb then resetTarget=t end
            end
          end
        end
        if showNames and width>=slot then
          local u=((i-first)%16)*slot
          local v=((i-first)//16)*nameLength
          gfx.a,gfx.mode=1,4
          gfx.blit(3,1,0,u,v,slot,nameLength,x+(width-slot)//2,mb-nameLength-px(3),slot,nameLength)
          gfx.mode=0
        end
        if showBadge then
          if group.armed then rect(x,mb,width,badgeH-1,C.armed) end
          font(short and 9 or (compact and 12 or 15),true)
          local numberW,numberH=gfx.measurestr(group.number)
          if numberW>width then
            font(9,true)
            numberW,numberH=gfx.measurestr(group.number)
          end
          if numberW<=width then label(x+(width-numberW)//2,mb+(badgeH-numberH)//2,group.number,C.text) end
        elseif group.armed then
          rect(x,y,width,1,C.armed)
        end
        x=x+width+gap
      end
    else
      for lane=groups[row.first].first,groups[row.last].last do updateTrackMeter(tracks[lane],0) end
    end
  end
  resetPeaks(resetTarget)
  rect(0,h-footer,w,footer,C.panel)
  if compact or footer<px(43) then
    if hover and footer>=px(14) then
      channelDetails(hover,w,h,px(10))
    elseif scrollable and w>=px(130) and footer>=px(18) then
      font(11)
      local range=string.format("Tracks %d–%d of %d",first,last,#groups)
      label(px(10),h-px(18),cropped(range,w-px(106)),C.secondary)
    end
    return
  end
  local clips,missingArmed={},{}
  local firstMissingArmed
  for _,t in ipairs(tracks) do
    if t.mem.clip then clips[#clips+1]=t.badge end
    if t.lane==1 and t.armed and not t.ready then
      missingArmed[#missingArmed+1]=t.number
      firstMissingArmed=firstMissingArmed or t
    end
  end
  font(15,true)
  local readiness="INPUTS READY   "..readyCount.." / "..total
  label(px(12),h-px(43),readiness,readyCount==total and C.text or C.hot)
  local clipX=px(32)+gfx.measurestr(readiness)
  local summary="CLIP   "..(#clips==0 and "0" or table.concat(clips,", "))
  label(clipX,h-px(43),cropped(summary,w-clipX-px(12)),#clips>0 and C.clip or C.secondary)
  if hover then
    channelDetails(hover,w,h,px(12))
    return
  end
  font(14)
  local detail=""
  if #missingArmed==1 then
    detail="Check armed input  "..missingArmed[1].."  "..firstMissingArmed.name.."   ·   "..firstMissingArmed.status
  elseif #missingArmed>0 then
    detail="Check armed inputs  "..table.concat(missingArmed,", ")
  end
  if scrollable then
    local range=string.format("Tracks %d–%d of %d  ·  Scroll for more",first,last,#groups)
    detail=detail=="" and range or range.."     "..detail
  end
  if detail~="" then label(px(12),h-px(22),cropped(detail,w-px(106)),C.secondary) end
end
gfx.ext_retina=1
gfx.init(title,1392,720,dockState)
r.atexit(function()
  stopLiveInput()
  stopPlayback()
end)
-- Compose each frame offscreen. Growing the backing store in blocks avoids
-- repeatedly discarding it while a window edge is being dragged.
gfx.clear=-1
local bufferW,bufferH=0,0
local function present(state,key)
  local w,h=gfx.w,gfx.h
  if w<=0 or h<=0 then return end
  local buffered=w<=8192 and h<=8192
  if buffered and (w>bufferW or h>bufferH) then
    bufferW=math.max(bufferW,math.ceil(w/128)*128)
    bufferH=math.max(bufferH,math.ceil(h/128)*128)
    gfx.setimgdim(2,bufferW,bufferH)
  end
  gfx.dest=buffered and 2 or -1
  local down=gfx.mouse_cap & 1 ~= 0
  local clicked=down and not lastMouse
  lastMouse=down
  local overlayOpen=inlineSettings~=nil
  drawFrame(state,clicked and not overlayOpen)
  settingsButton(w,h,clicked and not overlayOpen)
  if inlineSettings then
    local scale=math.min(displayScale,w/settingsWidth,h/settingsHeight)
    if not inlineSettings(key,clicked and overlayOpen,(w-settingsWidth*scale)/2,(h-settingsHeight*scale)/2,scale,false) then
      inlineSettings=nil
    end
    fontSlots,nextFontSlot={},1
  end
  if buffered then
    gfx.dest=-1
    gfx.a=1
    gfx.mode=6 -- Copy exact framebuffer pixels, with no alpha blending or filtering.
    gfx.blit(2,1,0,0,0,w,h,0,0,w,h)
    gfx.mode=0
  end
  gfx.update()
end
local rightWasDown=false
local function loop()
  local key=gfx.getchar()
  if key<0 then
    if inlineSettings then inlineSettings(key,false,0,0,1,true) end
    return
  end
  local now=r.time_precise()
  syncDock(now)
  local rightDown=gfx.mouse_cap & 2 ~= 0
  if rightDown and not rightWasDown and not inlineSettings then
    windowMenu()
    now=r.time_precise()
  end
  rightWasDown=rightDown
  if now-lastDraw>=1/60 or (gfx.mouse_cap & 1 ~= 0)~=lastMouse or (inlineSettings and key~=0) then
    syncPreferences()
    local current=r.EnumProjects(-1,"")
    if current~=project then
      project,tracks,groups,history,lastScan,atlasDirty=current,{},{},{},-1,true
      layoutRevision=layoutRevision+1
      rowOffset=0
      nextDiskCheck=0
      stopPlayback()
    end
    if now-lastScan>=0.25 then scan() lastScan=now end
    if now>=nextDiskCheck then
      timeLeft=diskTimeLeft()
      nextDiskCheck=now+2
    end
    local retina=(onMac and gfx.ext_retina) or 1
    if retina~=displayScale then
      displayScale=retina
      atlasDirty=true
    end
    local state=r.GetPlayStateEx(project)
    syncMeasurementSource(state,now)
    syncPlaybackPosition(state,now)
    if inputSession>0 then
      if r.FOH_InputUpdate(inputSession,deviceInputs)>0 then lastInputUpdate=now end
      inputFresh=now-lastInputUpdate<0.5
    end
    local elapsed=lastDraw<0 and 1/60 or now-lastDraw
    attackMix=attack==0 and 1 or 1-math.exp(-3000*elapsed/attack)
    releaseMix=release==0 and 1 or 1-math.exp(-3000*elapsed/release)
    postTick=math.floor(now*historyRate)
    present(state,key)
    lastDraw=now
  end
  r.defer(loop)
end
loop()
