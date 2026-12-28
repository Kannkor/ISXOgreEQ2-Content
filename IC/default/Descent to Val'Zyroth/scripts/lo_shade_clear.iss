; public: lo_shade_clear - the whole Primordial Strata shade room by sneak + Backstab, run on the SCOUT
; public: (Keramos Caverns: Primordial Strata [Untold Heroic]). Any scout can do it: it uses that class's own stealth.
; public: The zone file starts it. By hand:  run "Ogre/EQ2/IC/default/Descent to Val'Zyroth/scripts/lo_shade_clear"

; public: 15 kills in a fixed order, each with its own route, trigger and camp. Each kill is one lo_shade_kill run; this script
; public: binds the ids (they change every spawn) and chains the runs. Tokens:
; public: @S:x:z           the living shade standing nearest x,z (a static, or a roamer on that dig spot), within 5 m
; public: @R:ax:az:bx:bz   the roamer whose lane runs between dig spots a and b (nearest that segment, within 5 m)
; public: @D               Dagnab the Derelict
; public: LOOK:x:z:h       the shade that stands still at x,z has to face heading h (40 degrees either way): looked at before the run, before
; public: each new try and all the way to it (lo_shade_kill); dead = dropped
; public: The last shade is not stabbed in the room (LureLast).
; public: A shade already dead (no match) skips its kill. A kill that leaves its target alive stops the clear: "lo_shade_clear: FAILED ..." and a
; public: person takes over.
; public: Caught (combat, or dead) does not stop it: he runs to the group, the shades come along, and while the group holds them he
; public: sneaks again and stabs them there (StabWithGroup). Then the clear goes on with the shades that are left.
; public: Before: bot running (not paused), slurries and deposits at the entrance already pulled.

variable string Lane1="@R:-77.9:-312.4:-145.4:-356.4"
variable string Lane2="@R:-149.1:-333.3:-79.6:-338.6"
variable string Lane3="@R:-86.5:-297.0:-98.2:-366.2"
variable string Lane4="@R:-73.4:-326.1:-144.5:-321.6"
variable string Lane5="@R:-119.0:-280.9:-67.7:-282.6"
variable string Lane6="@R:-64.2:-291.1:-107.8:-308.5"
; public: this scout's own long stealth (Sneak, Stealth, Shroud or Spiritshroud by class), found among its abilities; a string: the id can be past an int
variable string StealthId=0
variable bool Failed=FALSE
variable bool Finished=FALSE
; public: who runs the IC (the zone file's startScript hands it over): a failed clear goes back to this toon. Empty = run by hand
variable string Leader
; public: a failed run whose walk back never reached the group: he stays sneaking with attacks off
variable bool Stranded=FALSE
; public: the scout's options were changed: atexit puts them back, failed or not
variable bool Changed=FALSE
; public: the clear failed because he was caught in the middle of it (in combat, or dead already), not over a setting or a shade that stands wrong
variable bool Caught=FALSE
; public: the last shades died beside the group: he is there already, nothing to walk back from
variable bool WithGroup=FALSE
; public: his own attacks are on (see Attacks)
variable bool AttacksOn=TRUE
; public: ShadeHere: the shade it returned is on him
variable bool ShadeOnMe=FALSE
; public: the last shade has seen him, as it was meant to (LureLast)
variable bool Lured=FALSE
; public: the one new try after a clear that failed without him being caught has been used
variable bool Retried=FALSE
; public: lane token -> roamer id (or NONE once seen dead/absent), so a dead roamer costs one 10 s look per clear
variable collection:string LaneId
variable string OldCancel
; public: lanes 1 and 3: when each was last seen landing on a dig spot (RunningTime; 0 = not seen yet) - see RunnersStill
variable int Land1=0
variable int Land3=0
variable string LogFile="${LavishScript.HomeDirectory}/Scripts/OgreSave/EQ2/IC/shade_clear_${Me.Name}.log"

; public: every message goes to the console and to OgreSave/EQ2/IC/shade_clear_<toon>.log (no return value touched: an atom)
atom(script) ShadeLog(string what)
{
	echo ${Time.Time24} lo_shade_clear: ${what}
	redirect -append "${LogFile}" echo "${Time.Time24} lo_shade_clear: ${what}"
}

function main(string lead="")
{
	Leader:Set["${lead}"]
	ShadeLog "START (${Me.Name}, back to ${Leader})"
	; public: never run unless Dagnab is up and a shade is left (the clear is only the way to him)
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
	; public: never with a slurry or deposit still up in the shade room or on the way in: the scout would walk into it sneaking
	call AddsLeft
	if ${Return.NotNULLOrEmpty}
	{
		ShadeLog "SKIP - adds still up: ${Return}- pet-pull them first"
		Failed:Set[TRUE]
		return
	}
	; public: this scout's own stealth: each class has it under another name, so it is looked up, not named (level 1 on every scout: an assassin's
	; public: Slip Away lasts as long but ends in combat)
	StealthId:Set["${OgreBotAPI.Abilities.FindCastableID["GrantsStealth","=","TRUE","IsSelfAbility","=","TRUE","MaxDuration",">","600","Level","=","1","-SkipAbilityAvailable","-IgnoreGUI"]}"]
	if !${StealthId.NotNULLOrEmpty} || ${StealthId.Equal[0]}
	{
		ShadeLog "SKIP - no lasting stealth of my own in this character's ability export (it has to be a scout)"
		Failed:Set[TRUE]
		return
	}
	; public: every roamer is looked for itself (13 s for all six)
	call LookLanes "${Lane1}" "${Lane2}" "${Lane3}" "${Lane4}" "${Lane5}" "${Lane6}"
	; public: writes Dagnab's walk to a file and, the moment he is caught, where every shade stands and how it is turned
	if !${Script[lo_dagnab_watch](exists)}
		runscript "${Script.CurrentDirectory}/lo_dagnab_watch"
	Changed:Set[TRUE]
	; public: while sneaking: no casting at all (a cast breaks sneak) and stealth kept after a fight.
	; public: Both go back at the end, before the run reaches a named.
	OldCancel:Set["${OgreBotAPI.Options.Value[checkbox_settings_cancelinvisaftercombat]}"]
	call Attacks FALSE
	oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_settings_cancelinvisaftercombat FALSE TRUE
	call CheckOptions

	; public: caught does not stop the scout when he can get to the group: he can still do it there. Caught = to the group,
	; public: stab what came along there, then go on with the shades that are left. Four rounds at most.
	variable int round
	for (round:Set[1] ; public: ${round} <= 4 ; round:Inc)
	{
		if ${round} > 1
		{
			ShadeLog "round ${round}: on with the shades that are left"
			Failed:Set[FALSE]
			Land1:Set[0]
			Land3:Set[0]
			LaneId:Clear
			call LookLanes "${Lane1}" "${Lane2}" "${Lane3}" "${Lane4}" "${Lane5}" "${Lane6}"
		}
		Caught:Set[FALSE]
		Lured:Set[FALSE]
		call KillAll
		if !${Failed}
			break
		if !${Caught}
		{
			; public: a clear that gave up without him being caught (on the last shade, say) often works when started again: once more
			; public: by himself, from the group. Failed again = a person
			if ${Retried} || ${Me.InCombat} || ${Me.IsDead}
				break
			Retried:Set[TRUE]
			ShadeLog "failed, but not caught - back to the group, then once more"
			call BackToGroup
			if !${Return}
				break
			wait 300 ${Me.InCombat}
			if ${Me.InCombat} || ${Me.IsDead} || ${Math.Distance[${Me.X},${Me.Z},-153.9,-415.2]} > 25
				break
			continue
		}
		if ${Lured}
			ShadeLog "to the group with it"
		else
			ShadeLog "caught - to the group, to stab them there"
		; public: caught by himself in the room he can be dead 3 s later. All nine shades are on the group about 11 s after they see him, and
		; public: still there when he is up again
		if ${Me.IsDead}
		{
			ShadeLog "dead - up to 3 min for a res"
			wait 1800 !${Me.IsDead}
			if ${Me.IsDead}
				break
			wait 20
		}
		call BackToGroup
		if !${Return}
			break
		call StabWithGroup
		if !${Return}
			break
		call WhatIsLeft
		if ${Return.Equal[NOTHING]}
		{
			Failed:Set[FALSE]
			WithGroup:Set[TRUE]
			break
		}
		; public: an evac or a wipe took him out of here: the IC starts over, and so does this
		if ${Math.Distance[${Me.X},${Me.Z},-153.9,-415.2]} > 25
		{
			ShadeLog "no longer at the entrance camp - not going on by myself"
			break
		}
	}

	Finished:Set[TRUE]
	if ${Failed}
	{
		; public: out of the room and back to the group, still holding attacks; atexit gives him his attacks back there
		ShadeLog "FAILED - back to the group. Evac resets the shades (the dead ones stay dead), then run it again"
		oc !c -TTS igw:${Me.Name}+groupleader "Shade clear failed"
		; public: dead: up to 3 min for a healer, or the walk back below cannot be made and he keeps his attacks off
		if ${Me.IsDead}
			wait 1800 !${Me.IsDead}
		; public: from the far kills it is ~120 m, too far for 15 s: he would drop sneak and get his attacks
		; public: back still in the shade room. Up to 60 s; not back by then = stay hidden with attacks off for a hand takeover
		call BackToGroup
		if !${Return}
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
		if !${WithGroup}
			call Move -135.5:90.2:-385.6 -153.9:78.1:-415.2
		call Count
		ShadeLog "DONE - ${Return} shade(s) left"
	}
	call DropSneak
}

; public: One pass over the 15 kills. It ends early when a kill fails or he is caught (Fail).
function KillAll()
{
	if ${Failed}
		return
	call Sneak
	; public: go straight to the room camp -121.5,-362.5 and do kills 1-4 from there - the two statics first (at once), then the two roamers.
	; public: The kill-2 static can spawn 1.3 m closer and has sensed him at 8.8 m; from this camp it is ~10.9 m away, the kill-1 static ~12.3 m, the lane 1 path 18.2 m
	; public: the walk in and kills 1-2 each wait until lanes 1 and 3 - the only ones that run straight at them - have just
	; public: stopped (a roamer can sense him on the walk in)
	call Move -135.5:90.2:-385.6
	call RunnersStill 17 "the walk in"
	; public: the two door shades never turn by themselves: one that is turned was disturbed and would see him come in, so he does not go
	call FacingAway -133.5:-359.6:84 -115.1:-370.8:288
	call Move -121.5:92.16:-362.5
	; public: 1: static -133.5,-359.6
	call NearPoint -133.5 -359.6
	if !${Return.Equal[NONE]}
		call RunnersStill 16 "kill 1"
	call Kill "@S:-133.5:-359.6" now LOOK:-133.5:-359.6:84 -123.6:92.6:-358.5 -132.5:92.8:-359.5 KILL:@S:-133.5:-359.6 -121.5:92.16:-362.5
	; public: 2: static -115.1,-370.8
	call NearPoint -115.1 -370.8
	if !${Return.Equal[NONE]}
		call RunnersStill 16 "kill 2"
	call Kill "@S:-115.1:-370.8" now LOOK:-115.1:-370.8:288 -116.0:92.7:-370.5 KILL:@S:-115.1:-370.8 -121.5:92.16:-362.5
	; public: 3-4: lane 1 at its SW spot, then lane 3 at its S spot, both waited for at the room camp -121.5,-362.5
	; public: (waiting at -103.5,-358.9 instead gets him sensed)
	call Move -121.5:92.16:-362.5
	; public: both are safe from this camp and the order does not matter - take whichever lands first, then the other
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
		; public: one (or both) already dead: the old order handles what is left
		call Kill "${Lane1}" -145.4:-356.4 -137.2:93.0:-352.7 -144.5:93.0:-356.0 KILL -121.5:92.16:-362.5
		call Kill "${Lane3}" -98.2:-366.2 -103.5:93.9:-358.9 -98.8:93.9:-365.4 KILL -121.5:92.16:-362.5
	}
	call Move -122.96:92.3:-353.64
	; public: 5-6: static -134.4,-330.3, then lane 2 at its W spot, from -122.96,-353.64
	; public: 5: as soon as lane 2 lands at EITHER of its dig spots
	call FirstLanding "${Lane2}" -79.6 -338.6 "${Lane2}" -149.1 -333.3
	variable string l2side
	variable int l2landT
	l2side:Set["${Return}"]
	l2landT:Set[${Script.RunningTime}]
	if !${Failed}
		call Kill "@S:-134.4:-330.3" now LOOK:-134.4:-330.3:108 -125.8:93.0:-333.1 -133.4:93.0:-330.6 KILL:@S:-134.4:-330.3 -122.96:92.3:-353.64
	; public: 6: when lane 2 landed at its W spot (B) and is still standing there after the static, take it now
	; public: instead of waiting a whole lap for its next landing. Only within 12 s of the landing (it stands 22 s or more; the
	; public: walk in and stab take about 7 s)
	variable bool l2now
	l2now:Set[FALSE]
	if ${l2side.Equal[B]} && !${Failed} && ${Math.Calc[${Script.RunningTime}-${l2landT}]} <= 12000
	{
		call Resolve "${Lane2}"
		if !${Return.Equal[NONE]} && ${Math.Distance[${Actor[id,${Return}].X},${Actor[id,${Return}].Z},-149.1,-333.3]} < 1.5
			l2now:Set[TRUE]
	}
	if ${l2now}
	{
		ShadeLog "kill 6: lane 2 still on its W spot ${Math.Calc[(${Script.RunningTime}-${l2landT})/1000].Precision[1]} s after landing - go now"
		call Kill "${Lane2}" NOW:-149.1:-333.3 -140.7:92.2:-336.5 -148.2:92.2:-333.7 KILL -122.96:92.3:-353.64 -128.28:93.2:-341.37
	}
	else
		call Kill "${Lane2}" -149.1:-333.3 -140.7:92.2:-336.5 -148.2:92.2:-333.7 KILL -122.96:92.3:-353.64 -128.28:93.2:-341.37
	; public: 7: lane 4 at its W spot, from -128.28,-341.37
	call Kill "${Lane4}" -144.5:-321.6 -132.49:93.0:-323.68 -143.5:92.4:-321.8 KILL -132.49:93.0:-323.68 -128.28:93.2:-341.37
	; public: 10: static -81.7,-343.4, same gate, from -93.79,-344.0
	call Move -93.79:93.5:-344.0
	; public: this one has been found at heading 119, not 258, and saw him from 2.5 m: all eight came. The headings of the
	; public: nine that stand still were read on two catches: the five read twice were the same both times; this one
	; public: and the one at -134.4,-330.3 have one good reading, and face away from the side he comes from, as they should
	call Kill "${Lane6}" -64.19:-291.15 LOOK:-81.7:-343.4:258 -82.65:94.0:-343.64 KILL:@S:-81.7:-343.4 -93.79:93.5:-344.0
	call Move -86.85:93.3:-326.38
	; public: 11-12: statics -72.9,-333.1 and -74.2,-315.8 - no wait (nothing to wait for here)
	call Kill "@S:-72.9:-333.1" now LOOK:-72.9:-333.1:288 -81.44:92.5:-330.30 -73.83:92.1:-332.77 KILL:@S:-72.9:-333.1 LOOK:-74.2:-315.8:240 -82.02:92.5:-320.29 -75.10:92.1:-316.29 KILL:@S:-74.2:-315.8 -86.85:93.3:-326.38
	; public: 8-9: statics -116.8,-315.4 and -110.9,-312.6 - after 10-12, BEFORE the lane 6 roamer, and only
	; public: once lane 6 lands at its E spot: at its W spot -107.8,-308.5 it stands 5 m from the -110.9 static (it has seen
	; public: the scout in front of it on the way in and killed him).
	call Move -108.01:93.85:-328.34
	call Kill "${Lane6}" -64.19:-291.15 LOOK:-116.8:-315.4:156 -113.1:94.0:-323.7 -116.34:94.1:-316.34 KILL:@S:-116.8:-315.4 LOOK:-110.9:-312.6:156 -107.24:94.0:-320.83 -110.49:94.2:-313.51 KILL:@S:-110.9:-312.6 -108.01:93.85:-328.34
	call Move -85.66:93.36:-317.41
	; public: 13: lane 6 at its W spot
	call Kill "${Lane6}" -107.76:-308.48 -98.8:94.0:-308.0 -106.8:94.3:-308.4 KILL -98.8:94.0:-308.0 -85.66:93.36:-317.41
	call Move -94.30:93.52:-312.28
	; public: 14: static -104.8,-297.7 near Dagnab's loop
	; public: keep the check for the named - hold until Dagnab is 25 m from the kill spot (shuts out his 4 nearest stops)
	call Kill "@S:-104.8:-297.7" now HOLD:@D:-104.01:-297.85:-104.01:-297.85:25 LOOK:-104.8:-297.7:102 -104.01:93.1:-297.85 KILL -94.30:93.52:-312.28
	; public: 15: lane 5, the last one
	call LureLast
}

; public: The last shade: he lets it see him and stabs it beside the group. Stabbed in the room it took 1 to 15 minutes and was
; public: where three of the five failed clears ended - its W spot can only be reached past Dagnab, so a landing had to fall together with one of
; public: his far stops. And alone it is weak, the game says so: "Attack one, attack all! The kobold shades gain strength in numbers!" with more of
; public: them, "The lone kobold shade is all bluster, some bite!" with one. Once it caught him by accident, followed him to the group and
; public: was dead there 18 s later; Dagnab stayed where he was.
; public: Its E spot -67.65,-282.6 faces 313, away from the room. He stands 8 m in front of it, still sneaking: from the front they have noticed him
; public: at 9 to 10 m. On twelve recorded walks Dagnab never came nearer to that spot, or to the way there, than 15 m, and nearly always stood 19 m off.
function LureLast()
{
	if ${Failed}
		return
	variable int id
	variable int left
	variable int t
	variable int since=0
	variable bool up=FALSE
	call Resolve "${Lane5}"
	if ${Return.Equal[NONE]}
	{
		ShadeLog "skip ${Lane5} - not found"
		return
	}
	id:Set[${Return}]
	call Alive
	left:Set[${Return}]
	if ${left} != 1
	{
		call Fail "${left} shades alive where the last one should be alone - it does not get to see me"
		return
	}
	call CheckSneak
	if ${Failed}
		return
	ShadeLog "the last shade (${id}): to the front of its E spot, to let it see me"
	; public: round by the kill 11 camp: the straight way passes Dagnab 3 m closer
	call Move -86.85:93.3:-326.38
	call DagnabAway 19 -66.0:-295.0 -61.0:-286.5
	if ${Failed}
		return
	t:Set[${Script.RunningTime}]
	OgreBotAPI.Movement:NavTo[${Me.Name},-61.0,88.1,-286.5]
	; public: it is there every 65 s or so, for 22 s
	while !${Me.InCombat}
	{
		if ${Me.IsDead} || !${Actor[id,${id}](exists)} || ${Actor[id,${id}].IsDead}
		{
			call Fail "the last shade is gone, or I am dead"
			return
		}
		if ${Math.Calc[${Script.RunningTime}-${t}]} > 200000
		{
			call Fail "the last shade never noticed me"
			return
		}
		if ${Math.Distance[${Actor[id,${id}].X},${Actor[id,${id}].Z},-67.65,-282.6]} < 1.5
		{
			if ${since} == 0
				since:Set[${Script.RunningTime}]
			; public: stood there for 4 s with him in place and nothing: up to its nose
			if !${up} && !${Me.IsMoving} && ${Math.Calc[${Script.RunningTime}-${since}]} > 4000 && ${Math.Distance[${Me.X},${Me.Z},-61.0,-286.5]} < 3
			{
				up:Set[TRUE]
				ShadeLog "not noticed at ${Actor[id,${id}].Distance} m - up to it"
				OgreBotAPI.Movement:NavTo[${Me.Name},${Actor[id,${id}].X},${Actor[id,${id}].Y},${Actor[id,${id}].Z}]
			}
		}
		else
			since:Set[0]
		wait 1
	}
	OgreBotAPI.Movement:NavStop[${Me.Name}]
	ShadeLog "it has seen me: ${Actor[id,${id}].Name} at ${Actor[id,${id}].Distance} m, after ${Math.Calc[(${Script.RunningTime}-${t})/1000].Int} s"
	Lured:Set[TRUE]
	Caught:Set[TRUE]
	Failed:Set[TRUE]
}

; public: Waits until Dagnab is r m or more from every point (x:z). 4 min at most, then the clear fails
function DagnabAway(float r, ... p)
{
	if ${Failed}
		return
	variable string ids
	variable int id
	variable int i
	variable bool near=TRUE
	variable int t=${Script.RunningTime}
	ids:Set["${OgreBotAPI.Actors.FindIDs["Name == 'Dagnab the Derelict' && !IsDead"]}"]
	if !${ids.NotNULLOrEmpty}
		return
	id:Set[${ids.Token[1,|]}]
	while ${near}
	{
		if ${Me.InCombat}
		{
			call Fail "combat while waiting for Dagnab to move off"
			return
		}
		call CheckSneak
		if ${Failed}
			return
		if ${Math.Calc[${Script.RunningTime}-${t}]} > 240000
		{
			call Fail "Dagnab stayed within ${r.Precision[0]} m of the way for 4 min"
			return
		}
		near:Set[FALSE]
		for (i:Set[1] ; public: ${i} <= ${p.Size} ; i:Inc)
		{
			if ${Math.Distance[${Actor[id,${id}].X},${Actor[id,${id}].Z},${p[${i}].Token[1,:]},${p[${i}].Token[2,:]}]} < ${r}
				near:Set[TRUE]
		}
		if ${near}
			wait 2
	}
}

; public: how many shades are alive; -1 = the actor list could not be read
function Alive()
{
	variable string ids
	variable int i
	variable int n=0
	ids:Set["${OgreBotAPI.Actors.FindIDs["(Name == 'a sniveling shade' || Name == 'a Snarling Shade') && !IsDead"]}"]
	if ${ids.Equal[NULL]}
		return -1
	if !${ids.NotNULLOrEmpty}
		return 0
	for (i:Set[1] ; public: ${ids.Token[${i},|](exists)} ; i:Inc)
		n:Inc
	return ${n}
}

; public: Beside the group, with shades that came along. When all eight shades that were left came, six of them took
; public: the group 13.5 minutes with plain attacks; then the scout, put back in sneak by hand in the middle of the fight, killed with Backstab
; public: the last two 5 s apart, on one Sneak. So: while the group holds them, sneak (it can be cast in combat), step behind the nearest one,
; public: Backstab, the next one. Knocked out of sneak = sneak again. One minute without a kill = his plain attacks, as before.
; public: TRUE = none left here and the fight is over. FALSE = 2 minutes dead, or 15 minutes gone.
function StabWithGroup()
{
	variable int64 id=0
	variable bool behind
	variable int t=${Script.RunningTime}
	variable int last=${Script.RunningTime}
	variable int onMe=${Script.RunningTime}
	variable int dead=0
	variable int quiet=0
	variable int alone=0
	variable int kills=0
	variable int w
	variable bool plain=FALSE
	ShadeLog "with the group: sneaking again to stab the shades that came along"
	while ${Math.Calc[${Script.RunningTime}-${t}]} < 900000
	{
		if ${Me.IsDead}
		{
			dead:Inc
			if ${dead} > 120
			{
				ShadeLog "dead for 2 minutes"
				return FALSE
			}
			quiet:Set[0]
			last:Set[${Script.RunningTime}]
			wait 10
			continue
		}
		dead:Set[0]
		call ShadeHere
		if ${Return.Equal[NONE]}
		{
			if ${Me.InCombat}
			{
				; public: a fight with something else (Dagnab came along): he takes part
				quiet:Set[0]
				alone:Inc
				if ${alone} >= 10
					call Attacks TRUE
			}
			else
			{
				quiet:Inc
				if ${quiet} >= 6
				{
					ShadeLog "none left here - ${kills} by Backstab beside the group"
					call Attacks FALSE
					return TRUE
				}
			}
			wait 5
			continue
		}
		id:Set[${Return}]
		quiet:Set[0]
		alone:Set[0]
		if !${plain} && ${Math.Calc[${Script.RunningTime}-${last}]} > 60000
		{
			plain:Set[TRUE]
			ShadeLog "no kill in 60 s (sneaking ${Me.IsStealthed}, ${id} at ${Actor[id,${id}].Distance} m) - plain attacks for the rest of this fight"
			OgreBotAPI.Movement:NavStop[${Me.Name}]
			call Attacks TRUE
		}
		if ${plain}
		{
			wait 10
			continue
		}
		call Attacks FALSE
		; public: every one here is on him: a hit ends the sneak, so the tank gets up to 8 s to take one
		if ${ShadeOnMe}
		{
			if ${Math.Calc[${Script.RunningTime}-${onMe}]} < 8000
			{
				wait 3
				continue
			}
		}
		else
			onMe:Set[${Script.RunningTime}]
		if !${Me.IsStealthed}
		{
			if ${Me.IsMoving}
			{
				OgreBotAPI.Movement:NavStop[${Me.Name}]
				wait 3
				continue
			}
			if ${Me.CastingSpell}
			{
				wait 2
				continue
			}
			Me.Ability[id,${StealthId}]:Use
			wait 25 ${Me.IsStealthed}
			continue
		}
		call Behind ${id}
		behind:Set[${Return}]
		if ${behind} && ${Actor[id,${id}].Distance} < 2.9
		{
			OgreBotAPI.Movement:FaceActor[${Me.Name},${id}]
			eq2execute apply_verb ${id} Backstab
			wait 10 ${Actor[id,${id}].IsDead}
			if !${Actor[id,${id}](exists)} || ${Actor[id,${id}].IsDead}
			{
				kills:Inc
				last:Set[${Script.RunningTime}]
				ShadeLog "KILLED ${id} beside the group (${kills})"
			}
			continue
		}
		; public: Nav stops up to 2 m short of its goal: from the front side a point 3 m and my own size behind it, from its back the shade's own spot
		if ${behind}
			OgreBotAPI.Movement:NavTo[${Me.Name},${Actor[id,${id}].X},${Actor[id,${id}].Y},${Actor[id,${id}].Z}]
		else
			OgreBotAPI.Movement:NavTo[${Me.Name},${OgreBotAPI.Position.AtAngleNoTargetSize[0,${id},3]}]
		for (w:Set[1] ; public: ${w} <= 25 ; w:Inc)
		{
			wait 1
			if !${Me.IsStealthed} || ${Me.IsDead} || !${Actor[id,${id}](exists)} || ${Actor[id,${id}].IsDead}
				break
			call Behind ${id}
			if ${Return} && ${Actor[id,${id}].Distance} < 2.9
				break
		}
	}
	ShadeLog "still fighting after 15 minutes"
	return FALSE
}

; public: The nearest live shade within 20 m that has seen somebody (the game renames it 'a Snarling Shade'): one that is on somebody else first.
; public: ShadeOnMe = it is on him, and so is every other one here. NONE = none
function ShadeHere()
{
	variable string ids
	variable int64 id=0
	variable int64 other=0
	variable int64 mine=0
	variable float dOther=20
	variable float dMine=20
	variable int i
	ShadeOnMe:Set[FALSE]
	ids:Set["${OgreBotAPI.Actors.FindIDs["Name == 'a Snarling Shade' && !IsDead"]}"]
	if !${ids.NotNULLOrEmpty}
		return NONE
	for (i:Set[1] ; public: ${ids.Token[${i},|](exists)} ; i:Inc)
	{
		id:Set[${ids.Token[${i},|]}]
		if !${Actor[id,${id}](exists)}
			continue
		if ${Actor[id,${id}].Target.ID} == ${Me.ID}
		{
			if ${Actor[id,${id}].Distance} < ${dMine}
			{
				dMine:Set[${Actor[id,${id}].Distance}]
				mine:Set[${id}]
			}
		}
		elseif ${Actor[id,${id}].Distance} < ${dOther}
		{
			dOther:Set[${Actor[id,${id}].Distance}]
			other:Set[${id}]
		}
	}
	if ${other} != 0
		return ${other}
	if ${mine} == 0
		return NONE
	ShadeOnMe:Set[TRUE]
	return ${mine}
}

; public: TRUE = he stands behind that shade, half a meter or more past its middle: nearer to a point behind it than to the one in front
function Behind(int64 id)
{
	variable string b
	variable string f
	variable float db
	variable float df
	b:Set["${OgreBotAPI.Position.AtAngleNoTargetSize[0,${id},3]}"]
	f:Set["${OgreBotAPI.Position.AtAngleNoTargetSize[180,${id},3]}"]
	if !${b.NotNULLOrEmpty} || !${f.NotNULLOrEmpty}
		return FALSE
	db:Set[${Math.Distance[${Me.X},${Me.Z},${b.Token[1,","]},${b.Token[3,","]}]}]
	df:Set[${Math.Distance[${Me.X},${Me.Z},${f.Token[1,","]},${f.Token[3,","]}]}]
	if ${Math.Calc[${df}-${db}]} >= 1
		return TRUE
	return FALSE
}

; public: NOTHING = no shade alive any more, or Dagnab is dead (the clear is only the way to him). SHADES = go on
function WhatIsLeft()
{
	variable string ids
	variable int i
	for (i:Set[1] ; public: ${i} <= 10 ; i:Inc)
	{
		ids:Set["${OgreBotAPI.Actors.FindIDs["Name == 'Dagnab the Derelict' || ((Name == 'a sniveling shade' || Name == 'a Snarling Shade') && !IsDead)"]}"]
		; public: NULL = the actor list could not be read, which is not "none left"
		if ${ids.Equal[NULL]}
		{
			wait 10
			continue
		}
		ids:Set["${OgreBotAPI.Actors.FindIDs["(Name == 'a sniveling shade' || Name == 'a Snarling Shade') && !IsDead"]}"]
		if !${ids.NotNULLOrEmpty}
			return NOTHING
		ids:Set["${OgreBotAPI.Actors.FindIDs["Name == 'Dagnab the Derelict' && !IsDead"]}"]
		if !${ids.NotNULLOrEmpty}
			return NOTHING
		return SHADES
	}
	return SHADES
}

; public: His own attacks: FALSE holds them and every cast (a swing or a cast ends the sneak), TRUE gives them back
function Attacks(bool on)
{
	if ${on}
	{
		if ${AttacksOn}
			return
		AttacksOn:Set[TRUE]
		OgreBotAPI.Combat:SetNoOffensive[${Me.Name},FALSE,shade]
		OgreBotAPI.Combat:SetNoDefensive[${Me.Name},FALSE,shade]
		oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_settings_disablecaststack FALSE TRUE
		return
	}
	if !${AttacksOn}
		return
	AttacksOn:Set[FALSE]
	OgreBotAPI.Combat:SetNoOffensive[${Me.Name},TRUE,shade]
	OgreBotAPI.Combat:SetNoDefensive[${Me.Name},TRUE,shade]
	oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_settings_disablecaststack TRUE TRUE
}

; public: To the group, wherever it is NOW. If Dagnab wakes up on the last kill the group runs in to him, and a walk to the camp they
; public: just left would leave the scout to die alone. So: after the toon that runs the IC, again whenever that toon has moved on,
; public: until he has been within 8 m of it for 2 s. Run by hand (no name) or the toon not in the actor list: the entrance camp, as before.
; public: Returns TRUE when he is there; FALSE after 60 s, or dead.
function BackToGroup()
{
	variable string ids
	variable int64 id
	variable float x=-153.9
	variable float y=78.1
	variable float z=-415.2
	variable float gx=0
	variable float gz=0
	variable int near=0
	variable int t=${Script.RunningTime}
	while ${Math.Calc[${Script.RunningTime}-${t}]} < 60000 && !${Me.IsDead}
	{
		if ${Leader.NotNULLOrEmpty}
		{
			ids:Set["${OgreBotAPI.Actors.FindIDs["Name == '${Leader}'"]}"]
			if ${ids.NotNULLOrEmpty}
			{
				id:Set[${ids.Token[1,|]}]
				if ${Actor[id,${id}](exists)}
				{
					x:Set[${Actor[id,${id}].X}]
					y:Set[${Actor[id,${id}].Y}]
					z:Set[${Actor[id,${id}].Z}]
				}
			}
		}
		if ${Math.Distance[${Me.X},${Me.Z},${x},${z}]} < 8
		{
			near:Inc
			if ${near} >= 4
				return TRUE
		}
		else
		{
			near:Set[0]
			if ${Math.Distance[${gx},${gz},${x},${z}]} > 6
			{
				OgreBotAPI.Movement:NavTo[${Me.Name},${x},${y},${z}]
				gx:Set[${x}]
				gz:Set[${z}]
			}
		}
		wait 5
	}
	return FALSE
}

; public: back with the group: out of sneak before they move on.
; public: Any cast ends it, so the way the bot's own CancelInvis does it: Transmute, then Esc for its window. CancelInvis itself
; public: reads IsInvis only, and Sneak is IsStealthed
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

; public: restores run however the script ends (done, failed or ended by hand)
function atexit()
{
	; public: flag 20 on the toon that runs the IC = this script has ended, however it ended (the zone file's ent.shades waits for it)
	if ${Leader.NotNULLOrEmpty}
		oc !ci -FlagToon ${Leader} 20
	; public: ended early (by hand, or by lo_ic_guard when IC stops): stop the kill and the walk where he is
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
	; public: the first walk of the clear switched his camp spot off, and it does not come back by itself: without this nothing brings him back
	; public: to the group afterwards. Only when he is back; ended early he would walk through the room
	if ${Finished}
		OgreBotAPI.CampSpot:Resume[${Me.Name}]
}

; public: both options must really be set before he sneaks
function CheckOptions()
{
	wait 10
	if !${OgreBotAPI.Options.Value[checkbox_settings_disablecaststack].Equal[TRUE]}
		call Fail "Disable Cast Stack did not turn on"
	if !${OgreBotAPI.Options.Value[checkbox_settings_cancelinvisaftercombat].Equal[FALSE]}
		call Fail "Cancel Invis After Combat did not turn off"
}

; public: cast once at the start; it stays up. Before each kill only check it is still up.
; public: First 15 s out of combat and not casting: the bot casts Transmute on fresh loot after a kill, which breaks sneak, and
; public: No Invis Casting reads only IsInvis, not IsStealthed.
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

; public: Gone = sneak again, right where he stands. Sneak can end by itself while he waits for a landing (no fight, nothing
; public: cast; the game says "Your movement is normal again"). Without a look before each run he would run in unhidden and all nine would come
function CheckSneak()
{
	variable int t=${Script.RunningTime}
	if ${Me.IsStealthed}
		return
	; public: a second look, so that one wrong reading does not stop him
	wait 3
	if ${Me.IsStealthed}
		return
	if !${Me.InCombat} && !${Me.IsDead}
	{
		OgreBotAPI.Movement:NavStop[${Me.Name}]
		ShadeLog "sneak has ended by itself at ${Me.X.Precision[1]},${Me.Z.Precision[1]} - sneaking again"
		while !${Me.IsStealthed} && !${Me.InCombat} && !${Me.IsDead} && ${Math.Calc[${Script.RunningTime}-${t}]} < 15000
		{
			if !${Me.IsMoving} && !${Me.CastingSpell}
			{
				Me.Ability[id,${StealthId}]:Use
				wait 25 ${Me.IsStealthed}
			}
			wait 2
		}
	}
	if !${Me.IsStealthed}
		call Fail "sneak dropped"
}

; public: walk to points in order (no kill)
function Move(... p)
{
	if ${Failed}
		return
	variable int i
	variable int t
	for (i:Set[1] ; public: ${i} <= ${p.Size} ; i:Inc)
	{
		OgreBotAPI.Movement:NavTo[${Me.Name},${p[${i}].Token[1,:]},${p[${i}].Token[2,:]},${p[${i}].Token[3,:]}]
		t:Set[${Script.RunningTime}]
		while ${Math.Distance[${Me.X},${Me.Z},${p[${i}].Token[1,:]},${p[${i}].Token[3,:]}]} >= 2.5
		{
			if ${Me.InCombat} || ${Me.IsDead} || ${Math.Calc[${Script.RunningTime}-${t}]} > 15000
			{
				call Fail "move to ${p[${i}]}"
				return
			}
			if !${Me.IsStealthed}
			{
				call CheckSneak
				if ${Failed}
					return
				OgreBotAPI.Movement:NavTo[${Me.Name},${p[${i}].Token[1,:]},${p[${i}].Token[2,:]},${p[${i}].Token[3,:]}]
				t:Set[${Script.RunningTime}]
			}
			wait 1
		}
	}
}

; public: one lo_shade_kill run; every @ token is turned into an id first
; public: trigger NOW:x:z = the roamer was just seen landing at x,z: go at once, but a retry waits for its next landing there
function Kill(... p)
{
	if ${Failed}
		return
	variable string args
	variable string again
	variable string first
	variable int i
	for (i:Set[1] ; public: ${i} <= ${p.Size} ; i:Inc)
	{
		if ${p[${i}].StartsWith[NOW:]}
		{
			args:Set["${args} now"]
			again:Set["${again} ${p[${i}].Right[${Math.Calc[${p[${i}].Length}-4].Int}]}"]
			continue
		}
		if ${p[${i}].StartsWith[LOOK:]}
		{
			call FacingAway ${p[${i}].Right[${Math.Calc[${p[${i}].Length}-5].Int}]}
			if ${Failed}
				return
			call NearPoint ${p[${i}].Token[2,:]} ${p[${i}].Token[3,:]}
			if ${Return.Equal[NONE]}
				continue
			again:Set["${again} LOOK:${Return}:${p[${i}].Token[4,:]}"]
			args:Set["${args} LOOK:${Return}:${p[${i}].Token[4,:]}"]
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
	; public: no stab left (every target already dead): nothing to do
	if !${args.Find[KILL]}
		return
	ShadeLog "kill ${p[1]} = ${first}"
	; public: a roamer can leave its landing spot before the scout reaches it. Out of combat and the roamer still up: wait for its
	; public: next landing and run the same kill again, for up to 10 min.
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
			for (k:Set[2] ; public: ${k} <= ${p.Size} ; k:Inc)
			{
				if ${p[${k}].StartsWith[LOOK:]}
					call FacingAway ${p[${k}].Right[${Math.Calc[${p[${k}].Length}-5].Int}]}
			}
			call CheckSneak
			if ${Failed}
				return
			args:Set["${again}"]
			ShadeLog "${p[1]} (${first}) missed, out of combat - try ${try}: ${args}"
		}
		runscript "${Script.CurrentDirectory}/lo_shade_kill" ${args}
		wait 10
		while ${Script[lo_shade_kill](exists)}
			wait 5
		wait 10
		; public: let the walk back to the wait spot finish before the next try
		s:Set[0]
		while ${Me.IsMoving} && ${s} < 150
		{
			s:Inc
			wait 1
		}
		if ${Me.InCombat} || ${Me.IsDead}
			break
		left:Set[0]
		for (k:Set[2] ; public: ${k} <= ${p.Size} ; k:Inc)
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
	; public: every target of this run must be dead now: the trigger actor on a bare KILL, and each KILL:@ target
	for (i:Set[2] ; public: ${i} <= ${p.Size} ; i:Inc)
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
	if ${Me.InCombat} || ${Me.IsDead}
		call Fail "in combat after ${p[1]} (dead ${Me.IsDead})"
}

function Fail(string why)
{
	Failed:Set[TRUE]
	; public: dead is out of combat, so it is checked too: otherwise it would count as a missed stab and he would wait for the next landing
	if ${Me.InCombat} || ${Me.IsDead}
		Caught:Set[TRUE]
	ShadeLog "FAILED ${why}"
}

; public: @S / @R / @D / KILL:@... / x:z:@D:... / HOLD:@D:... -> ids; anything else unchanged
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
		; public: a roamer is on one of its two dig spots at least every ~8.5 s (walk 7.6-8.2 s): bind it there, never by its lane
		; public: (lane 3 bends 12 m). Look 10 s, then remember that it is dead.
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

; public: watches two roamers and returns A or B for whichever ARRIVES at its spot first (seen away first, then within
; public: 1.5 m), or NONE if either cannot be found or nothing lands in 15 min
function FirstLanding(string ta, float ax, float az, string tb, float bx, float bz)
{
	variable int ia
	variable int ib
	variable bool awayA=FALSE
	variable bool awayB=FALSE
	variable int t=${Script.RunningTime}
	if ${Failed}
		return NONE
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
		call CheckSneak
		if ${Failed}
			return FAIL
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

; public: the living shade within 1.5 m of x,z (no two standing points are closer than 5 m); NONE if none
function NearPoint(float x, float z)
{
	variable string ids
	variable int64 id
	variable int i
	ids:Set["${OgreBotAPI.Actors.FindIDs["Name == 'a sniveling shade' && !IsDead"]}"]
	if !${ids.NotNULLOrEmpty}
		return NONE
	for (i:Set[1] ; public: ${ids.Token[${i},|](exists)} ; i:Inc)
	{
		id:Set[${ids.Token[${i},|]}]
		if ${Actor[id,${id}](exists)} && ${Math.Distance[${Actor[id,${id}].X},${Actor[id,${id}].Z},${x},${z}]} < 1.5
			return ${id}
	}
	return NONE
}

; public: Each point is x:z:heading of a shade that stands still. One found there but turned more than 40 degrees away from its heading fails
; public: the clear; a dead one is skipped.
function FacingAway(... p)
{
	if ${Failed}
		return
	variable int i
	variable float off
	for (i:Set[1] ; public: ${i} <= ${p.Size} ; i:Inc)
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

; public: slurries and deposits within 75 m (2D) of the shade room's middle (-115,-345) or of the entrance camp
; public: (-135.5,-385.6). The Voice's deposits (x -300 and west) are 150 m+ away and do not count.
function AddsLeft()
{
	variable string ids
	variable int64 id
	variable int i
	variable string s
	ids:Set["${OgreBotAPI.Actors.FindIDs["(Name == 'suspended slurry' || Name == 'a liquid deposit') && !IsDead"]}"]
	; public: NULL = the actor list could not be read, which is not "none left"
	if ${ids.Equal[NULL]}
		return "unknown, the actor list could not be read "
	; public: an empty text still has a Token 1, so it never goes into the loop
	if !${ids.NotNULLOrEmpty}
		return ""
	for (i:Set[1] ; public: ${ids.Token[${i},|](exists)} ; i:Inc)
	{
		id:Set[${ids.Token[${i},|]}]
		if ${Math.Distance[${Actor[id,${id}].X},${Actor[id,${id}].Z},-115,-345]} < 75 || ${Math.Distance[${Actor[id,${id}].X},${Actor[id,${id}].Z},-135.5,-385.6]} < 75
			s:Concat["${Actor[id,${id}].Name} ${id} (${Actor[id,${id}].X.Precision[0]},${Actor[id,${id}].Z.Precision[0]}) "]
	}
	return "${s}"
}

; public: Waits until lanes 1 and 3 both stand on a dig spot they reached at most maxS seconds ago (a stop is 22.4 s or more, so
; public: what is left covers the walk that follows), or are dead. Only a landing that was SEEN counts. 5 min at most, then goes on.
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
		call CheckSneak
		if ${Failed}
			return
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


; public: which roamers are dead, up front: every lane not settled yet is watched AT ONCE (one 13 s look: a roamer is never
; public: off both dig spots longer than its 6.6-11.8 s run), not 10 s per lane as each kill comes
function LookLanes(... l)
{
	variable int i
	variable int t=${Script.RunningTime}
	variable int open=1
	while ${open} > 0 && ${Math.Calc[${Script.RunningTime}-${t}]} < 13000
	{
		open:Set[0]
		for (i:Set[1] ; public: ${i} <= ${l.Size} ; i:Inc)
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
	for (i:Set[1] ; public: ${i} <= ${l.Size} ; i:Inc)
	{
		if !${LaneId.Element["${l[${i}]}"](exists)}
		{
			LaneId:Set["${l[${i}]}",NONE]
			dead:Concat[" ${i}"]
		}
	}
	ShadeLog "roamers checked in ${Math.Calc[(${Script.RunningTime}-${t})/1000].Int} s - dead lanes:${dead}"
}

