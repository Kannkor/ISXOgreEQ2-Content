; lo_shade_clear - the whole Primordial Strata shade room by sneak + Backstab, run on the SCOUT
; (Keramos Caverns: Primordial Strata [Untold Heroic]). Any scout can do it: it uses that class's own stealth.
; The zone file starts it. By hand:  run "Ogre/EQ2/IC/default/Descent to Val'Zyroth/scripts/lo_shade_clear"
;
; 15 kills in a fixed order, each with its own route, trigger and camp. Each kill is one lo_shade_kill run; this script
; binds the ids (they change every spawn) and chains the runs. Tokens:
;   @S:x:z           the living shade standing nearest x,z (a static, or a roamer on that dig spot), within 5 m
;   @R:ax:az:bx:bz   the roamer whose lane runs between dig spots a and b (nearest that segment, within 5 m)
;   @D               Dagnab the Derelict
; A shade already dead (no match) skips its kill. A kill that leaves its target alive, or combat, stops the clear:
; "lo_shade_clear: FAILED ..." and a person takes over.
; Before: bot running (not paused), slurries and deposits at the entrance already pulled.

variable string Lane1="@R:-77.9:-312.4:-145.4:-356.4"
variable string Lane2="@R:-149.1:-333.3:-79.6:-338.6"
variable string Lane3="@R:-86.5:-297.0:-98.2:-366.2"
variable string Lane4="@R:-73.4:-326.1:-144.5:-321.6"
variable string Lane5="@R:-119.0:-280.9:-67.7:-282.6"
variable string Lane6="@R:-64.2:-291.1:-107.8:-308.5"
; this scout's own long stealth (Sneak, Stealth, Shroud or Spiritshroud by class), found in its ability export; a string: the id can be past an int
variable string StealthId=0
variable bool Failed=FALSE
variable bool Finished=FALSE
; a failed run whose walk back never reached the group: the scout stays sneaking with attacks off
variable bool Stranded=FALSE
; the scout's options were changed: atexit puts them back, failed or not
variable bool Changed=FALSE
; lane token -> roamer id (or NONE once seen dead/absent), so a dead roamer costs one 10 s look per clear
variable collection:string LaneId
variable string OldCancel
; lanes 1 and 3: when each was last seen landing on a dig spot (RunningTime; 0 = not seen yet) - see RunnersStill
variable int Land1=0
variable int Land3=0
variable string LogFile="${LavishScript.HomeDirectory}/Scripts/OgreSave/EQ2/IC/shade_clear_${Me.Name}.log"

; every message goes to the console and to OgreSave/EQ2/IC/shade_clear_<toon>.log (no return value touched: an atom)
atom(script) ShadeLog(string what)
{
	echo ${Time.Time24} lo_shade_clear: ${what}
	redirect -append "${LogFile}" echo "${Time.Time24} lo_shade_clear: ${what}"
}

function main()
{
	ShadeLog "START (${Me.Name})"
	; never run unless Dagnab is up and a shade is left (the clear is only the way to him)
	variable string up
	up:Set["${OgreBotAPI.Actors.FindIDs["Name == 'Dagnab the Derelict' && !IsDead"]}"]
	if !${up.NotNULLOrEmpty}
	{
		ShadeLog "SKIP - Dagnab is not up"
		Failed:Set[TRUE]
		return
	}
	up:Set["${OgreBotAPI.Actors.FindIDs["(Name == 'a sniveling shade' || Name == 'a Snarling Shade') && !IsDead"]}"]
	if !${up.NotNULLOrEmpty}
	{
		ShadeLog "SKIP - no shade left"
		Failed:Set[TRUE]
		return
	}
	; never with a slurry or deposit still up in the shade room or on the way in: the scout would walk into it sneaking
	call AddsLeft
	if ${Return.NotNULLOrEmpty}
	{
		ShadeLog "SKIP - adds still up: ${Return}- pet-pull them first"
		Failed:Set[TRUE]
		return
	}
	; this scout's own stealth: each class has it under another name, so it is looked up, not named (level 1 on every scout: an assassin's
	; Slip Away lasts as long but ends in combat)
	StealthId:Set["${OgreBotAPI.Abilities.FindCastableID["GrantsStealth","=","TRUE","IsSelfAbility","=","TRUE","MaxDuration",">","600","Level","=","1","-SkipAbilityAvailable","-IgnoreGUI"]}"]
	if !${StealthId.NotNULLOrEmpty} || ${StealthId.Equal[0]}
	{
		ShadeLog "SKIP - no lasting stealth of my own in this character's ability export (it has to be a scout)"
		Failed:Set[TRUE]
		return
	}
	; every roamer is looked for itself (13 s for all six)
	call LookLanes "${Lane1}" "${Lane2}" "${Lane3}" "${Lane4}" "${Lane5}" "${Lane6}"
	; Dagnab watcher from the start, so his stop timing is known by kill 15
	if !${Script[lo_dagnab_watch](exists)}
		runscript "${Script.CurrentDirectory}/lo_dagnab_watch"
	Changed:Set[TRUE]
	OgreBotAPI.Combat:SetNoOffensive[${Me.Name},TRUE,shade]
	OgreBotAPI.Combat:SetNoDefensive[${Me.Name},TRUE,shade]
	; while sneaking: no casting at all (a cast breaks sneak) and stealth kept after a fight.
	; Both go back at the end, before the run reaches a named.
	OldCancel:Set["${OgreBotAPI.Options.Value[checkbox_settings_cancelinvisaftercombat]}"]
	oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_settings_disablecaststack TRUE TRUE
	oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_settings_cancelinvisaftercombat FALSE TRUE
	call CheckOptions
	call Sneak

	; straight to the room camp -121.5,-362.5, and kills 1-4 from there: the two statics first, then the two roamers.
	; The walk in and kills 1-2 each wait until lanes 1 and 3 - the only ones that run straight at them - have just stopped
	call Move -135.5:90.2:-385.6
	call RunnersStill 17 "the walk in"
	; the two door shades never turn by themselves: one that is turned was disturbed and would see him come in, so he does not go
	call FacingAway -133.5:-359.6:84 -115.1:-370.8:288
	call Move -121.5:92.16:-362.5
	; 1: static -133.5,-359.6
	call NearPoint -133.5 -359.6
	if !${Return.Equal[NONE]}
		call RunnersStill 16 "kill 1"
	call Kill "@S:-133.5:-359.6" now -123.6:92.6:-358.5 -132.5:92.8:-359.5 KILL:@S:-133.5:-359.6 -121.5:92.16:-362.5
	; 2: static -115.1,-370.8
	call NearPoint -115.1 -370.8
	if !${Return.Equal[NONE]}
		call RunnersStill 16 "kill 2"
	call Kill "@S:-115.1:-370.8" now -116.0:92.7:-370.5 KILL:@S:-115.1:-370.8 -121.5:92.16:-362.5
	; 3-4: lane 1 at its SW spot, then lane 3 at its S spot, both waited for at the room camp
	call Move -121.5:92.16:-362.5
	; both are safe from this camp and the order does not matter - take whichever lands first, then the other
	call FirstLanding "${Lane1}" -145.4 -356.4 "${Lane3}" -98.2 -366.2
	if ${Return.Equal[A]}
	{
		call Kill "${Lane1}" NOW:-145.4:-356.4 -137.2:93.0:-352.7 -144.5:93.0:-356.0 KILL -121.5:92.16:-362.5
		call Kill "${Lane3}" -98.2:-366.2 -103.5:93.9:-358.9 -98.8:93.9:-365.4 KILL -121.5:92.16:-362.5
	}
	elseif ${Return.Equal[B]}
	{
		call Kill "${Lane3}" NOW:-98.2:-366.2 -103.5:93.9:-358.9 -98.8:93.9:-365.4 KILL -121.5:92.16:-362.5
		call Kill "${Lane1}" -145.4:-356.4 -137.2:93.0:-352.7 -144.5:93.0:-356.0 KILL -121.5:92.16:-362.5
	}
	else
	{
		; one (or both) already dead: the old order handles what is left
		call Kill "${Lane1}" -145.4:-356.4 -137.2:93.0:-352.7 -144.5:93.0:-356.0 KILL -121.5:92.16:-362.5
		call Kill "${Lane3}" -98.2:-366.2 -103.5:93.9:-358.9 -98.8:93.9:-365.4 KILL -121.5:92.16:-362.5
	}
	call Move -122.96:92.3:-353.64
	; 5-6: static -134.4,-330.3, then lane 2 at its W spot, from -122.96,-353.64
	; 5: as soon as lane 2 lands at EITHER of its dig spots
	call FirstLanding "${Lane2}" -79.6 -338.6 "${Lane2}" -149.1 -333.3
	if !${Failed}
		call Kill "@S:-134.4:-330.3" now -125.8:93.0:-333.1 -133.4:93.0:-330.6 KILL:@S:-134.4:-330.3 -122.96:92.3:-353.64
	call Kill "${Lane2}" -149.1:-333.3 -140.7:92.2:-336.5 -148.2:92.2:-333.7 KILL -122.96:92.3:-353.64 -128.28:93.2:-341.37
	; 7: lane 4 at its W spot, from -128.28,-341.37
	call Kill "${Lane4}" -144.5:-321.6 -132.49:93.0:-323.68 -143.5:92.4:-321.8 KILL -132.49:93.0:-323.68 -128.28:93.2:-341.37
	; 10: static -81.7,-343.4, same gate, from -93.79,-344.0
	call Move -93.79:93.5:-344.0
	call Kill "${Lane6}" -64.19:-291.15 -82.65:94.0:-343.64 KILL:@S:-81.7:-343.4 -93.79:93.5:-344.0
	call Move -86.85:93.3:-326.38
	; 11-12: statics -72.9,-333.1 and -74.2,-315.8 - no wait
	call Kill "@S:-72.9:-333.1" now -81.44:92.5:-330.30 -73.83:92.1:-332.77 KILL:@S:-72.9:-333.1 -82.02:92.5:-320.29 -75.10:92.1:-316.29 KILL:@S:-74.2:-315.8 -86.85:93.3:-326.38
	; 8-9: statics -116.8,-315.4 and -110.9,-312.6 - after 10-12, BEFORE the lane 6 roamer, and only once lane 6 lands
	; at its E spot: at its W spot -107.8,-308.5 it stands 5 m from the -110.9 static.
	call Move -108.01:93.85:-328.34
	call Kill "${Lane6}" -64.19:-291.15 -113.1:94.0:-323.7 -116.34:94.1:-316.34 KILL:@S:-116.8:-315.4 -107.24:94.0:-320.83 -110.49:94.2:-313.51 KILL:@S:-110.9:-312.6 -108.01:93.85:-328.34
	call Move -85.66:93.36:-317.41
	; 13: lane 6 at its W spot
	call Kill "${Lane6}" -107.76:-308.48 -98.8:94.0:-308.0 -106.8:94.3:-308.4 KILL -98.8:94.0:-308.0 -85.66:93.36:-317.41
	call Move -94.30:93.52:-312.28
	; 14: static -104.8,-297.7 near Dagnab's loop
	; hold until Dagnab is 25 m from the kill spot (shuts out his 4 nearest stops)
	call Kill "@S:-104.8:-297.7" now HOLD:@D:-104.01:-297.85:-104.01:-297.85:25 -104.01:93.1:-297.85 KILL -94.30:93.52:-312.28
	call Move -98.94:92.46:-305.27
	; 15: lane 5 at its W spot. Go within 10 s of the landing when Dagnab is 19 m+ from both route points; stab and come
	; straight back
	call Kill "${Lane5}" -118.96:-280.90 DAG:-103.19:-291.50:-105.86:-280.57:19:0:0:10 -98.94:92.46:-305.27 -103.19:92.58:-291.50 -105.86:93.02:-280.57 -118.18:91.9:-280.72 KILL DAGHOLD:-103.19:-291.50:-105.86:-280.57:19:0:0 -105.86:93.02:-280.57 -103.19:92.58:-291.50 -98.94:92.46:-305.27

	; a HOLD that timed out leaves him at the kill spot past Dagnab: that is a failure, not a walk home
	if !${Failed} && ${Math.Distance[${Me.X},${Me.Z},-98.94,-305.27]} > 4
		call Fail "kill 15 did not end at its camp"

	Finished:Set[TRUE]
	if ${Failed}
	{
		; out of the room and back to the group, still holding attacks; atexit gives him his attacks back there
		ShadeLog "FAILED - back to the group. Evac resets the shades (the dead ones stay dead), then run it again"
		oc !c -TTS igw:${Me.Name}+groupleader "Shade clear failed"
		OgreBotAPI.Movement:NavTo[${Me.Name},-153.9,78.1,-415.2]
		; from the far kills it is about 120 m: wait up to 60 s. Not back by then = stay hidden with attacks off for a hand
		; takeover
		wait 600 ${Math.Distance[${Me.X},${Me.Z},-153.9,-415.2]} < 3
		if ${Math.Distance[${Me.X},${Me.Z},-153.9,-415.2]} >= 3
		{
			Stranded:Set[TRUE]
			OgreBotAPI.Movement:NavStop[${Me.Name}]
			ShadeLog "FAILED and NOT back with the group after 60 s - left sneaking with attacks off at ${Me.X.Precision[1]},${Me.Y.Precision[1]},${Me.Z.Precision[1]}"
			oc !c -TTS igw:${Me.Name}+groupleader "Shade clear failed, scout not back"
			return
		}
	}
	else
	{
		call Move -135.5:90.2:-385.6 -153.9:78.1:-415.2
		call Count
		ShadeLog "DONE - ${Return} shade(s) left"
	}
	call DropSneak
}

; back with the group: out of sneak before they move on.
; Any cast ends it, so the way the bot's own CancelInvis does it: Transmute, then Esc for its window. CancelInvis itself
; reads IsInvis only, and Sneak is IsStealthed
function DropSneak()
{
	if !${Me.IsStealthed} || ${Me.InCombat}
		return
	Me.Ability[id,3943362837]:Use
	wait 5
	press esc
	wait 20 !${Me.IsStealthed}
	ShadeLog "sneak: still stealthed ${Me.IsStealthed}"
}

; restores run however the script ends (done, failed or ended by hand)
function atexit()
{
	; ended early (by hand, or by the instance controller when its run stops): stop the kill and the walk where he is
	if !${Finished}
	{
		if ${Script[lo_shade_kill](exists)}
			endscript lo_shade_kill
		OgreBotAPI.Movement:NavStop[${Me.Name}]
		ShadeLog "ENDED early - stopped in place"
	}
	if ${Script[lo_dagnab_watch](exists)}
		endscript lo_dagnab_watch
	if !${Changed}
		return
	if ${Stranded}
	{
		ShadeLog "attacks and cast stack left OFF (not back with the group) - turn them on by hand once he is out"
		return
	}
	OgreBotAPI.Combat:SetNoOffensive[${Me.Name},FALSE,shade]
	OgreBotAPI.Combat:SetNoDefensive[${Me.Name},FALSE,shade]
	oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_settings_disablecaststack FALSE TRUE
	if ${OldCancel.NotNULLOrEmpty} && !${OldCancel.Equal[FALSE]}
		oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_settings_cancelinvisaftercombat ${OldCancel} TRUE
}

; both options must really be set before he sneaks
function CheckOptions()
{
	wait 10
	if !${OgreBotAPI.Options.Value[checkbox_settings_disablecaststack].Equal[TRUE]}
		call Fail "Disable Cast Stack did not turn on"
	if !${OgreBotAPI.Options.Value[checkbox_settings_cancelinvisaftercombat].Equal[FALSE]}
		call Fail "Cancel Invis After Combat did not turn off"
}

; cast once at the start; it stays up. Before each kill only check it is still up.
; First 15 s out of combat and not casting: the bot casts Transmute on fresh loot after a kill, which breaks sneak, and
; No Invis Casting reads only IsInvis, not IsStealthed.
function Sneak()
{
	variable int t=${Script.RunningTime}
	variable int quiet=${Script.RunningTime}
	while ${Math.Calc[${Script.RunningTime}-${quiet}]} < 15000
	{
		if ${Me.InCombat} || ${Me.CastingSpell}
			quiet:Set[${Script.RunningTime}]
		if ${Math.Calc[${Script.RunningTime}-${t}]} > 120000
		{
			call Fail "never 15 s quiet before sneaking"
			return
		}
		wait 5
	}
	if !${Me.IsStealthed} && ${Me.Ability[id,${StealthId}](exists)}
	{
		Me.Ability[id,${StealthId}]:Use
		wait 30 ${Me.IsStealthed}
	}
	if !${Me.IsStealthed}
		call Fail "not stealthed"
}

function CheckSneak()
{
	if !${Me.IsStealthed}
		call Fail "sneak dropped"
}

; walk to points in order (no kill)
function Move(... p)
{
	if ${Failed}
		return
	variable int i
	variable int t
	for (i:Set[1] ; ${i} <= ${p.Size} ; i:Inc)
	{
		OgreBotAPI.Movement:NavTo[${Me.Name},${p[${i}].Token[1,:]},${p[${i}].Token[2,:]},${p[${i}].Token[3,:]}]
		t:Set[${Script.RunningTime}]
		while ${Math.Distance[${Me.X},${Me.Z},${p[${i}].Token[1,:]},${p[${i}].Token[3,:]}]} >= 2.5
		{
			if ${Me.InCombat} || ${Math.Calc[${Script.RunningTime}-${t}]} > 15000
			{
				call Fail "move to ${p[${i}]}"
				return
			}
			wait 1
		}
	}
}

; one lo_shade_kill run; every @ token is turned into an id first
; trigger NOW:x:z = the roamer was just seen landing at x,z: go at once, but a retry waits for its next landing there
function Kill(... p)
{
	if ${Failed}
		return
	variable string args
	variable string again
	variable string first
	variable int i
	for (i:Set[1] ; ${i} <= ${p.Size} ; i:Inc)
	{
		if ${p[${i}].StartsWith[NOW:]}
		{
			args:Set["${args} now"]
			again:Set["${again} ${p[${i}].Right[${Math.Calc[${p[${i}].Length}-4].Int}]}"]
			continue
		}
		call Resolve "${p[${i}]}"
		if ${Return.Equal[NONE]}
		{
			if ${p[${i}].StartsWith[KILL:@]}
			{
				ShadeLog "${p[${i}]} already dead - that stab is dropped"
				continue
			}
			ShadeLog "skip ${p[1]} - ${p[${i}]} not found"
			if ${i} > 1
				call Fail "${p[${i}]} not found"
			return
		}
		if ${i} == 1
			first:Set["${Return}"]
		again:Set["${again} ${Return}"]
		args:Set["${args} ${Return}"]
	}
	call CheckSneak
	if ${Failed}
		return
	; no stab left (every target already dead): nothing to do
	if !${args.Find[KILL]}
		return
	ShadeLog "kill ${p[1]} = ${first}"
	; a roamer can leave its landing spot before the scout reaches it. Out of combat and the roamer still up: wait for its
	; next landing and run the same kill again, for up to 10 min.
	variable int try=0
	variable int s
	variable int left
	variable int k
	variable int t0=${Script.RunningTime}
	while TRUE
	{
		try:Inc
		if ${try} > 1
		{
			args:Set["${again}"]
			ShadeLog "${p[1]} (${first}) missed, out of combat - try ${try}: ${args}"
		}
		runscript "${Script.CurrentDirectory}/lo_shade_kill" ${args}
		wait 10
		while ${Script[lo_shade_kill](exists)}
			wait 5
		wait 10
		; let the walk back to the wait spot finish before the next try
		s:Set[0]
		while ${Me.IsMoving} && ${s} < 150
		{
			s:Inc
			wait 1
		}
		if ${Me.InCombat}
			break
		left:Set[0]
		for (k:Set[2] ; ${k} <= ${p.Size} ; k:Inc)
		{
			if ${p[${k}].Equal[KILL]}
			{
				if ${Actor[id,${first}](exists)} && !${Actor[id,${first}].IsDead}
					left:Inc
			}
			elseif ${p[${k}].StartsWith[KILL:@]}
			{
				call Resolve "${p[${k}].Right[${Math.Calc[${p[${k}].Length}-5].Int}]}"
				if !${Return.Equal[NONE]}
					left:Inc
			}
		}
		if ${left} == 0
			break
		if ${Math.Calc[${Script.RunningTime}-${t0}]} > 600000
			break
		wait 10
	}
	; every target of this run must be dead now: the trigger actor on a bare KILL, and each KILL:@ target
	for (i:Set[2] ; ${i} <= ${p.Size} ; i:Inc)
	{
		if ${p[${i}].Equal[KILL]}
		{
			if ${Actor[id,${first}](exists)} && !${Actor[id,${first}].IsDead}
				call Fail "${p[1]} (${first}) still alive"
		}
		elseif ${p[${i}].StartsWith[KILL:@]}
		{
			call Resolve "${p[${i}].Right[${Math.Calc[${p[${i}].Length}-5].Int}]}"
			if !${Return.Equal[NONE]}
				call Fail "${p[${i}]} still alive"
		}
	}
	if ${Me.InCombat}
		call Fail "in combat after ${p[1]}"
}

function Fail(string why)
{
	Failed:Set[TRUE]
	ShadeLog "FAILED ${why}"
}

; @S / @R / @D / KILL:@... / x:z:@D:... / HOLD:@D:... -> ids; anything else unchanged
function Resolve(string t)
{
	if ${t.StartsWith[KILL:]}
	{
		call Resolve "${t.Right[${Math.Calc[${t.Length}-5].Int}]}"
		if ${Return.Equal[NONE]}
			return NONE
		return "KILL:${Return}"
	}
	if ${t.Find[@D]}
	{
		variable string dag
		dag:Set["${OgreBotAPI.Actors.FindIDs["Name == 'Dagnab the Derelict'"]}"]
		if !${dag.NotNULLOrEmpty}
			return NONE
		return "${t.ReplaceSubstring[@D,${dag.Token[1,|]}]}"
	}
	if ${t.StartsWith[@S:]}
	{
		call NearPoint ${t.Token[2,:]} ${t.Token[3,:]}
		return "${Return}"
	}
	if ${t.StartsWith[@R:]}
	{
		; a roamer is on one of its two dig spots at least every ~8.5 s (walk 7.6-8.2 s): bind it there, never by its lane
		; (lane 3 bends 12 m). Look 10 s, then remember that it is dead.
		if ${LaneId.Element["${t}"](exists)}
		{
			if ${LaneId.Element["${t}"].Equal[NONE]}
				return NONE
			if ${Actor[id,${LaneId.Element["${t}"]}](exists)} && !${Actor[id,${LaneId.Element["${t}"]}].IsDead}
				return "${LaneId.Element["${t}"]}"
			LaneId:Set["${t}",NONE]
			return NONE
		}
		variable int w=0
		while ${w} < 20
		{
			call NearPoint ${t.Token[2,:]} ${t.Token[3,:]}
			if !${Return.Equal[NONE]}
			{
				LaneId:Set["${t}","${Return}"]
				return "${Return}"
			}
			call NearPoint ${t.Token[4,:]} ${t.Token[5,:]}
			if !${Return.Equal[NONE]}
			{
				LaneId:Set["${t}","${Return}"]
				return "${Return}"
			}
			wait 5
			w:Inc
		}
		LaneId:Set["${t}",NONE]
		return NONE
	}
	return "${t}"
}

; watches two roamers and returns A or B for whichever ARRIVES at its spot first (seen away first, then within
; 1.5 m), or NONE if either cannot be found or nothing lands in 15 min
function FirstLanding(string ta, float ax, float az, string tb, float bx, float bz)
{
	variable int ia
	variable int ib
	variable bool awayA=FALSE
	variable bool awayB=FALSE
	variable int t=${Script.RunningTime}
	call Resolve "${ta}"
	if ${Return.Equal[NONE]}
		return NONE
	ia:Set[${Return}]
	call Resolve "${tb}"
	if ${Return.Equal[NONE]}
		return NONE
	ib:Set[${Return}]
	ShadeLog "waiting for ${ia} at ${ax},${az} or ${ib} at ${bx},${bz}, whichever lands first"
	while ${Math.Calc[${Script.RunningTime}-${t}]} < 900000
	{
		if !${Actor[id,${ia}](exists)} || ${Actor[id,${ia}].IsDead} || !${Actor[id,${ib}](exists)} || ${Actor[id,${ib}].IsDead}
			return NONE
		if ${Me.InCombat}
		{
			call Fail "combat while waiting at the room camp"
			return FAIL
		}
		if ${Math.Distance[${Actor[id,${ia}].X},${Actor[id,${ia}].Z},${ax},${az}]} < 1.5
		{
			if ${awayA}
			{
				ShadeLog "${ia} landed first"
				return A
			}
		}
		else
			awayA:Set[TRUE]
		if ${Math.Distance[${Actor[id,${ib}].X},${Actor[id,${ib}].Z},${bx},${bz}]} < 1.5
		{
			if ${awayB}
			{
				ShadeLog "${ib} landed first"
				return B
			}
		}
		else
			awayB:Set[TRUE]
		wait 2
	}
	return NONE
}

; the living shade within 1.5 m of x,z (no two standing points are closer than 5 m); NONE if none
function NearPoint(float x, float z)
{
	variable string ids
	variable int64 id
	variable int i
	ids:Set["${OgreBotAPI.Actors.FindIDs["Name == 'a sniveling shade' && !IsDead"]}"]
	if !${ids.NotNULLOrEmpty}
		return NONE
	for (i:Set[1] ; ${ids.Token[${i},|](exists)} ; i:Inc)
	{
		id:Set[${ids.Token[${i},|]}]
		if ${Actor[id,${id}](exists)} && ${Math.Distance[${Actor[id,${id}].X},${Actor[id,${id}].Z},${x},${z}]} < 1.5
			return ${id}
	}
	return NONE
}

; Each point is x:z:heading of a shade that stands still. One found there but turned more than 40 degrees away from its heading fails
; the clear; a dead one is skipped.
function FacingAway(... p)
{
	if ${Failed}
		return
	variable int i
	variable float off
	for (i:Set[1] ; ${i} <= ${p.Size} ; i:Inc)
	{
		call NearPoint ${p[${i}].Token[1,:]} ${p[${i}].Token[2,:]}
		if ${Return.Equal[NONE]}
			continue
		off:Set[${Math.Abs[${Math.Calc[${Actor[id,${Return}].Heading}-${p[${i}].Token[3,:]}]}]}]
		if ${off} > 180
			off:Set[${Math.Calc[360-${off}]}]
		if ${off} > 40
		{
			call Fail "the shade at ${p[${i}].Token[1,:]},${p[${i}].Token[2,:]} is turned ${off.Precision[0]} degrees from how it stands - it would see him. Evac to reset the shades, then run it again"
			return
		}
	}
}

function Count()
{
	return ${OgreBotAPI.Actors.CountByName["a sniveling shade",-distance,150]}
}

; slurries and deposits within 75 m (2D) of the shade room's middle (-115,-345) or of the entrance camp
; (-135.5,-385.6). The Voice's deposits (x -300 and west) are 150 m+ away and do not count.
function AddsLeft()
{
	variable string ids
	variable int64 id
	variable int i
	variable string s
	ids:Set["${OgreBotAPI.Actors.FindIDs["(Name == 'suspended slurry' || Name == 'a liquid deposit') && !IsDead"]}"]
	; NULL = the actor list could not be read, which is not "none left"
	if ${ids.Equal[NULL]}
		return "unknown, the actor list could not be read "
	; an empty text still has a Token 1, so it never goes into the loop
	if !${ids.NotNULLOrEmpty}
		return ""
	for (i:Set[1] ; ${ids.Token[${i},|](exists)} ; i:Inc)
	{
		id:Set[${ids.Token[${i},|]}]
		if ${Math.Distance[${Actor[id,${id}].X},${Actor[id,${id}].Z},-115,-345]} < 75 || ${Math.Distance[${Actor[id,${id}].X},${Actor[id,${id}].Z},-135.5,-385.6]} < 75
			s:Concat["${Actor[id,${id}].Name} ${id} (${Actor[id,${id}].X.Precision[0]},${Actor[id,${id}].Z.Precision[0]}) "]
	}
	return "${s}"
}

; Waits until lanes 1 and 3 both stand on a dig spot they reached at most maxS seconds ago (a stop is 22.4 s or more, so
; what is left covers the walk that follows), or are dead. Only a landing that was SEEN counts. 5 min at most, then goes on.
function RunnersStill(int maxS, string what)
{
	if ${Failed}
		return
	variable int id1=0
	variable int id3=0
	variable bool away1=FALSE
	variable bool away3=FALSE
	variable bool ok1
	variable bool ok3
	variable int t=${Script.RunningTime}
	call Resolve "${Lane1}"
	if !${Return.Equal[NONE]}
		id1:Set[${Return}]
	call Resolve "${Lane3}"
	if !${Return.Equal[NONE]}
		id3:Set[${Return}]
	while ${Math.Calc[${Script.RunningTime}-${t}]} < 300000
	{
		if ${Me.InCombat}
		{
			call Fail "combat while waiting for ${what}"
			return
		}
		ok1:Set[TRUE]
		if ${id1} != 0 && ${Actor[id,${id1}](exists)} && !${Actor[id,${id1}].IsDead}
		{
			if ${Math.Distance[${Actor[id,${id1}].X},${Actor[id,${id1}].Z},-77.9,-312.4]} < 1.5 || ${Math.Distance[${Actor[id,${id1}].X},${Actor[id,${id1}].Z},-145.4,-356.4]} < 1.5
			{
				if ${away1}
				{
					away1:Set[FALSE]
					Land1:Set[${Script.RunningTime}]
				}
			}
			else
			{
				away1:Set[TRUE]
				Land1:Set[0]
			}
			if ${Land1} == 0 || ${Math.Calc[${Script.RunningTime}-${Land1}]} > ${Math.Calc[${maxS}*1000]}
				ok1:Set[FALSE]
		}
		ok3:Set[TRUE]
		if ${id3} != 0 && ${Actor[id,${id3}](exists)} && !${Actor[id,${id3}].IsDead}
		{
			if ${Math.Distance[${Actor[id,${id3}].X},${Actor[id,${id3}].Z},-86.5,-297.0]} < 1.5 || ${Math.Distance[${Actor[id,${id3}].X},${Actor[id,${id3}].Z},-98.2,-366.2]} < 1.5
			{
				if ${away3}
				{
					away3:Set[FALSE]
					Land3:Set[${Script.RunningTime}]
				}
			}
			else
			{
				away3:Set[TRUE]
				Land3:Set[0]
			}
			if ${Land3} == 0 || ${Math.Calc[${Script.RunningTime}-${Land3}]} > ${Math.Calc[${maxS}*1000]}
				ok3:Set[FALSE]
		}
		if ${ok1} && ${ok3}
		{
			ShadeLog "${what}: lanes 1 and 3 stand still - go after ${Math.Calc[(${Script.RunningTime}-${t})/1000].Int} s"
			return
		}
		wait 2
	}
	ShadeLog "${what}: lanes 1 and 3 never stood still together in 5 min - going anyway"
}


; which roamers are dead, up front: every lane not settled yet is watched AT ONCE (one 13 s look: a roamer is never
; off both dig spots longer than its 6.6-11.8 s run), not 10 s per lane as each kill comes
function LookLanes(... l)
{
	variable int i
	variable int t=${Script.RunningTime}
	variable int open=1
	while ${open} > 0 && ${Math.Calc[${Script.RunningTime}-${t}]} < 13000
	{
		open:Set[0]
		for (i:Set[1] ; ${i} <= ${l.Size} ; i:Inc)
		{
			if ${LaneId.Element["${l[${i}]}"](exists)}
				continue
			open:Inc
			call NearPoint ${l[${i}].Token[2,:]} ${l[${i}].Token[3,:]}
			if ${Return.Equal[NONE]}
				call NearPoint ${l[${i}].Token[4,:]} ${l[${i}].Token[5,:]}
			if !${Return.Equal[NONE]}
				LaneId:Set["${l[${i}]}","${Return}"]
		}
		wait 2
	}
	variable string dead
	for (i:Set[1] ; ${i} <= ${l.Size} ; i:Inc)
	{
		if !${LaneId.Element["${l[${i}]}"](exists)}
		{
			LaneId:Set["${l[${i}]}",NONE]
			dead:Concat[" ${i}"]
		}
	}
	ShadeLog "roamers checked in ${Math.Calc[(${Script.RunningTime}-${t})/1000].Int} s - dead lanes:${dead}"
}

