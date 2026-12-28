; public: lo_dagnab_watch - follows Dagnab the Derelict while lo_shade_clear runs (it starts and ends this)
; public: Globals read by lo_shade_kill's DagClear:
; public: LoDagId        Dagnab's actor id (0 = no live Dagnab)
; public: LoDagStopT     LavishScript.RunningTime when he stopped at his current spot (0 = moving, or a stop we did not see start)
; public: LoDagLeftNearT LavishScript.RunningTime he last left his close stop (default -98.7,-284.3)
; public: Also writes his track to OgreSave/EQ2/IC/dagnab_track_<toon>_<timestamp>.csv
variable(global) int LoDagId=0
variable(global) int LoDagStopT=0
variable(global) int LoDagLeftNearT=0
variable file F
variable string LogFile="${LavishScript.HomeDirectory}/Scripts/OgreSave/EQ2/IC/shade_clear_${Me.Name}.log"

function main(float nx=-100.22, float nz=-280.57)
{
	variable float x
	variable float z
	variable float px=0
	variable float pz=0
	variable bool moved=FALSE
	variable bool atNear=FALSE
	variable bool fought=FALSE
	variable string ids
	F:SetFilename["${LavishScript.HomeDirectory}/Scripts/OgreSave/EQ2/IC/dagnab_track_${Me.Name}_${Time.Timestamp}.csv"]
	F:Open
	F:Write["ms,id,x,z,event\n"]
	while TRUE
	{
		; public: which shade saw him: where he and every shade are, the moment he is in combat (once per fight)
		if ${Me.InCombat} && !${fought}
			call SaveShades
		fought:Set[${Me.InCombat}]
		if ${LoDagId} == 0 || !${Actor[id,${LoDagId}](exists)} || ${Actor[id,${LoDagId}].IsDead}
		{
			LoDagId:Set[0]
			LoDagStopT:Set[0]
			moved:Set[FALSE]
			ids:Set["${OgreBotAPI.Actors.FindIDs["Name == 'Dagnab the Derelict' && !IsDead"]}"]
			if ${ids.NotNULLOrEmpty}
				LoDagId:Set[${ids.Token[1,|]}]
			if ${LoDagId} == 0
			{
				wait 10
				continue
			}
		}
		x:Set[${Actor[id,${LoDagId}].X}]
		z:Set[${Actor[id,${LoDagId}].Z}]
		if ${Math.Distance[${x},${z},${px},${pz}]} > 0.15
		{
			if ${LoDagStopT} != 0
				F:Write["${LavishScript.RunningTime},${LoDagId},${px},${pz},left\n"]
			LoDagStopT:Set[0]
			moved:Set[TRUE]
		}
		elseif ${moved} && ${LoDagStopT} == 0
		{
			; public: only a stop we SAW him walk into is timed (a stop he was already on has an unknown age)
			LoDagStopT:Set[${LavishScript.RunningTime}]
			F:Write["${LavishScript.RunningTime},${LoDagId},${x},${z},stop\n"]
			F:Flush
		}
		if ${Math.Distance[${x},${z},${nx},${nz}]} < 1.5
			atNear:Set[TRUE]
		elseif ${atNear}
		{
			atNear:Set[FALSE]
			LoDagLeftNearT:Set[${LavishScript.RunningTime}]
		}
		px:Set[${x}]
		pz:Set[${z}]
		wait 2
	}
}

function SaveShades()
{
	variable string ids
	variable int64 id
	variable int i
	redirect -append "${LogFile}" echo "${Time.Time24} in combat at ${Me.X},${Me.Z} (stealthed ${Me.IsStealthed})"
	ids:Set["${OgreBotAPI.Actors.FindIDs["Name == 'a sniveling shade' || Name == 'a Snarling Shade'"]}"]
	if !${ids.NotNULLOrEmpty}
		return
	for (i:Set[1] ; public: ${ids.Token[${i},|](exists)} ; i:Inc)
	{
		id:Set[${ids.Token[${i},|]}]
		redirect -append "${LogFile}" echo "  ${id} ${Actor[id,${id}].Name} ${Actor[id,${id}].X},${Actor[id,${id}].Z} heading ${Actor[id,${id}].Heading} running ${Actor[id,${id}].IsRunning} dead ${Actor[id,${id}].IsDead} ${Actor[id,${id}].Distance} m"
	}
}

function atexit()
{
	F:Close
}
