; public: lo_clayvian_revive - the healer Revives the Cracked Clayvians at Valfrage while Foul-Feathered Guise is up.
; public: Target each Clayvian, THEN cast Revive; every attack setting off; only while the Guise buff is up - when it runs out with
; public: Clayvians left, the zone file pulls another slurry and runs this again.
; public: Ends with one of these in the console:  lo_clayvian_revive: DONE / NOGUISE / FAILED
; public: The zone file starts it (camp x y z, pull spot x y z are the defaults below)

; public: string: 3822430871 is past an int (it would become 2147483647)
variable string ReviveId=3822430871
variable string OldDCS
variable string OldPet
variable bool AllRestored=FALSE
variable string OldAssist
variable string OldAT
variable string OldATH
variable bool Restored=FALSE
variable bool Finished=FALSE
variable string LogFile="${LavishScript.HomeDirectory}/Scripts/OgreSave/EQ2/IC/clayvian_revive_${Me.Name}.log"

; public: every message goes to the console and to OgreSave/EQ2/IC/clayvian_revive_<toon>.log (an atom: it leaves Return alone)
atom(script) ReviveLog(string what)
{
	echo lo_clayvian_revive: ${what}
	redirect -append "${LogFile}" echo "${Time.Time24} lo_clayvian_revive: ${what}"
}

function main(float cx=90.62, float cy=128.95, float cz=-405.63, float px=100.68, float py=142.95, float pz=-423.66)
{
	variable string ids
	variable int i
	variable int id
	variable int t
	variable int tries=0
	ReviveLog "START (${Me.Name})"
	; public: the game says when the step is over: "With all Cracked Clayvians restored, any remaining fade into Keramos with them."
	Event[EQ2_onIncomingText]:AttachAtom[CR_IncomingText]
	; public: an option the profile never saved reads EMPTY = off
	OldDCS:Set["${OgreBotAPI.Options.Value[checkbox_settings_disablecaststack]}"]
	if !${OldDCS.NotNULLOrEmpty}
		OldDCS:Set[FALSE]
	oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_settings_disablecaststack TRUE TRUE
	; public: targeting a Clayvian makes the bot send a pet at it, and the flock comes. The pet stays home for the whole script.
	OldPet:Set["${OgreBotAPI.Options.Value[checkbox_settings_donotsendpettoattack]}"]
	if !${OldPet.NotNULLOrEmpty}
		OldPet:Set[FALSE]
	oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_settings_donotsendpettoattack TRUE TRUE
	eq2execute pet backoff
	OgreBotAPI.Combat:SetNoOffensive[${Me.Name},TRUE,Clayvian]
	OgreBotAPI.Combat:SetNoDefensive[${Me.Name},TRUE,Clayvian]
	wait 10

	; public: the Guise shows in Me.Effect a moment after the slurry dies: give it 6 s
	t:Set[${Script.RunningTime}]
	while !${Me.Effect[Foul-Feathered Guise](exists)} && ${Math.Calc[${Script.RunningTime}-${t}]} < 6000
		wait 2
	OgreBotAPI.Movement:NavTo[${Me.Name},${px},${py},${pz}]
	t:Set[${Script.RunningTime}]
	while ${Math.Distance[${Me.X},${Me.Z},${px},${pz}]} > 3 && ${Math.Calc[${Script.RunningTime}-${t}]} < 15000
		wait 2

	; public: the bot's assist / auto target would force the target back onto the tank: both off for the casts.
	; public: (Not a pause: the cast below goes through the bot's cast queue.)
	OldAssist:Set["${OgreBotAPI.Options.Value[checkbox_settings_assist]}"]
	if !${OldAssist.NotNULLOrEmpty}
		OldAssist:Set[FALSE]
	OldAT:Set["${OgreBotAPI.Options.Value[checkbox_autotarget_enabled]}"]
	if !${OldAT.NotNULLOrEmpty}
		OldAT:Set[FALSE]
	OldATH:Set["${OgreBotAPI.Options.Value[checkbox_settings_autotargetwhenhated]}"]
	if !${OldATH.NotNULLOrEmpty}
		OldATH:Set[FALSE]
	oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_settings_assist FALSE TRUE
	oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_autotarget_enabled FALSE TRUE
	oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_settings_autotargetwhenhated FALSE TRUE
	wait 5
	; public: target, 0.5 s, cast, wait out the 3 s cast, next.
	; public: Each Clayvian ONCE - fresh ids every start (a reset encounter gets new ids), each cast on once.
	variable index:int Todo
	ids:Set["${OgreBotAPI.Actors.FindIDs["Name == 'a Cracked Clayvian'"]}"]
	if ${ids.NotNULLOrEmpty}
	{
		for (i:Set[1] ; public: ${ids.Token[${i},|](exists)} ; i:Inc)
			Todo:Insert[${ids.Token[${i},|]}]
	}
	ReviveLog "${Todo.Used} to revive"
	for (i:Set[1] ; public: ${i} <= ${Todo.Used} ; i:Inc)
	{
		if ${AllRestored}
		{
			ReviveLog "DONE - all Cracked Clayvians restored"
			break
		}
		if !${Me.Effect[Foul-Feathered Guise](exists)}
		{
			ReviveLog "NOGUISE - buff is down, ${Math.Calc[${Todo.Used}-${i}+1].Int} left"
			break
		}
		Actor[id,${Todo[${i}]}]:DoTarget
		wait 5
		; public: Revive's recast is ~8 s: the bot's queue DROPS a cast that is not ready and each Clayvian gets only one try, so wait
		; public: (up to 8 s) for it to be ready. Not a range check - the cast stays blind.
		t:Set[${Script.RunningTime}]
		while !${Me.Ability[id,${ReviveId}].IsReady} && ${Math.Calc[${Script.RunningTime}-${t}]} < 8000
			wait 2
		OgreBotAPI.Abilities:CastNoChecks[${Me.Name},${ReviveId},lo_clayvian_revive]
		ReviveLog "cast on ${Todo[${i}]}"
		wait 35
	}
	ReviveLog "DONE"
	Finished:Set[TRUE]

	OgreBotAPI.Movement:NavTo[${Me.Name},${cx},${cy},${cz}]
	call Restore
}

function Restore()
{
	if ${Restored}
		return
	Restored:Set[TRUE]
	if ${OldAssist.NotNULLOrEmpty}
		oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_settings_assist ${OldAssist} TRUE
	if ${OldAT.NotNULLOrEmpty}
		oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_autotarget_enabled ${OldAT} TRUE
	if ${OldATH.NotNULLOrEmpty}
		oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_settings_autotargetwhenhated ${OldATH} TRUE
	OgreBotAPI.Combat:SetNoOffensive[${Me.Name},FALSE,Clayvian]
	OgreBotAPI.Combat:SetNoDefensive[${Me.Name},FALSE,Clayvian]
	if ${OldPet.NotNULLOrEmpty}
		oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_settings_donotsendpettoattack ${OldPet} TRUE
	if ${OldDCS.NotNULLOrEmpty}
		oc !ci -ChangeOgreBotUIOption ${Me.Name} checkbox_settings_disablecaststack ${OldDCS} TRUE
	ReviveLog "put back: disablecaststack ${OldDCS}, pet stays home ${OldPet}, assist ${OldAssist}, auto target ${OldAT}, target what hates me ${OldATH}"
}

atom(script) CR_IncomingText(string sText, int iChan)
{
	if ${sText.Find["all Cracked Clayvians restored"]}
		AllRestored:Set[TRUE]
}

function atexit()
{
	; public: ended early (by hand, or by the instance controller when its run stops): stop the walk where he is
	if !${Finished}
	{
		OgreBotAPI.Movement:NavStop[${Me.Name}]
		ReviveLog "ENDED early - stopped in place"
	}
	Event[EQ2_onIncomingText]:DetachAtom[CR_IncomingText]
	call Restore
}
