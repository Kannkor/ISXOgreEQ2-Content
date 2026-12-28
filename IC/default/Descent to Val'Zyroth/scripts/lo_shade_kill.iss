; public: lo_shade_kill - one sneak/backstab kill run with no pauses between legs (Primordial Strata shades).
; public: lo_shade_clear starts it:  lo_shade_kill <id> <trigger> <point> <point> ... KILL <point> ...
; public: id       the shade's actor id (bind it by position first; ids change)
; public: trigger  "x:z" = wait until the shade FRESHLY lands within 1.5 m of x:z (it must be seen away from it
; public: first), or "now" = go at once (statics)
; public: point    "x:y:z" waypoints, walked in order by OgreBotAPI.Movement:NavTo; the next leg starts as soon as
; public: we are within 2.5 m of the current point (no stop-and-settle)
; public: RECENT:<id>:<ax>:<az>:<bx>:<bz>:<maxS>  (optional, right after the trigger) the landing only counts if
; public: actor id is standing on spot a or b AND arrived there (seen away first) at most maxS seconds ago
; public: LOOK:<id>:<heading>  (optional, after the trigger) a shade that stands still: from here on, one turned more than 40 degrees from that
; public: heading ends the run, back to camp - he would walk into its face
; public: KILL     after the point before it: step in to the shade's own spot (nav stops up to 2 m short of a goal, so that is
; public: ~1.9 m behind it), apply_verb Backstab once it is < 2.9 m away, again after 1 s if it is still up. A shade
; public: that has left its spot is never followed: back to camp
; public: The last point should be the camp. If I enter combat at any time: nav straight to the last point and stop. The same when the sneak ends
; public: (lo_shade_clear sneaks again there and starts a new try).
; public: The bot must be running (not paused) - nav does not walk while paused.

variable string Camp
; public: the standing shades to keep an eye on, "id:heading" each (LOOK)
variable index:string Looks
variable string LogFile="${LavishScript.HomeDirectory}/Scripts/OgreSave/EQ2/IC/shade_clear_${Me.Name}.log"

; public: every message goes to the console and to OgreSave/EQ2/IC/shade_clear_<toon>.log (no return value touched: an atom)
atom(script) ShadeLog(string what)
{
	echo ${Time.Time24} lo_shade_kill: ${what}
	redirect -append "${LogFile}" echo "${Time.Time24} lo_shade_kill: ${what}"
}

function main(... a)
{
	if ${a.Size} < 3
	{
		ShadeLog "need <id> <trigger> <points...>"
		return
	}
	variable int id=${a[1]}
	variable string trig="${a[2]}"
	variable int i
	variable int t
	variable int close
	variable int stab
	; public: the last point walked to = where the shade to stab is standing (1 m from it)
	variable float sx=0
	variable float sz=0
	Camp:Set["${a[${a.Size}]}"]

	if !${Actor[id,${id}](exists)}
	{
		ShadeLog "ABORT no actor ${id}"
		return
	}

	; public: ---- trigger
	if !${trig.Equal[now]}
	{
		variable float tx=${trig.Token[1,:]}
		variable float tz=${trig.Token[2,:]}
		variable bool away=FALSE
		; public: where he stands for the wait (the last point is the camp AFTER the kill, which can be another spot)
		variable float wx=${Me.X}
		variable float wz=${Me.Z}
		; public: optional "x:z:<gateId>:<sx>:<sz>:<minS>:<maxS>" = the landing only counts if actor gateId was SEEN
		; public: leaving the spot sx,sz between minS and maxS seconds ago
		variable int gid=0
		variable float gx=0
		variable float gz=0
		variable int gmin=0
		variable int gmax=0
		variable bool gat=FALSE
		variable int gleft=0
		if ${trig.Count[:]} >= 6
		{
			gid:Set[${trig.Token[3,:]}]
			gx:Set[${trig.Token[4,:]}]
			gz:Set[${trig.Token[5,:]}]
			gmin:Set[${Math.Calc[${trig.Token[6,:]}*1000]}]
			gmax:Set[${Math.Calc[${trig.Token[7,:]}*1000]}]
		}
		; public: optional second gate: another roamer landed at one of its two spots under N s ago
		variable int rid=0
		variable float rax=0
		variable float raz=0
		variable float rbx=0
		variable float rbz=0
		variable int rmax=0
		variable bool rat=FALSE
		variable int rarr=0
		variable bool rok=TRUE
		; public: optional Dagnab gate: DAG:<ax>:<az>:<bx>:<bz>:<r>:<maxStoodS>:<lateS> - after the landing, go only while Dagnab
		; public: (tracked by lo_dagnab_watch) is r+ from both points and stopped 0.5-maxStood s ago; give up on this landing lateS s
		; public: after it
		variable bool dag
		variable float dax
		variable float daz
		variable float dbx
		variable float dbz
		variable float dr
		variable int dstood
		variable int dlate
		variable int dt2
		variable int landT
		variable float dr2
		variable int dmiss
		variable int missed
		dag:Set[FALSE]
		landT:Set[0]
		dr2:Set[0]
		dmiss:Set[0]
		missed:Set[0]
		if ${a.Size} >= 3 && ${a[3].StartsWith[DAG:]}
		{
			dag:Set[TRUE]
			dax:Set[${a[3].Token[2,:]}]
			daz:Set[${a[3].Token[3,:]}]
			dbx:Set[${a[3].Token[4,:]}]
			dbz:Set[${a[3].Token[5,:]}]
			dr:Set[${a[3].Token[6,:]}]
			; public: DAG:<ax>:<az>:<bx>:<bz>:<r>:<t1>:<t2>:<late> - go only while Dagnab left his close stop t1-t2 s ago
			dstood:Set[${Math.Calc[${a[3].Token[7,:]}*1000]}]
			dt2:Set[${Math.Calc[${a[3].Token[8,:]}*1000]}]
			dlate:Set[${Math.Calc[${a[3].Token[9,:]}*1000]}]
			; public: optional at its end, ":<r2>:<misses>": once that many landings were refused, r2 m is enough. His stops of 19 m+ can
			; public: miss every landing: 13 refused in 15 minutes has been seen, three of them with him at 18.5 m
			if ${a[3].Count[:]} >= 10
			{
				dr2:Set[${a[3].Token[10,:]}]
				dmiss:Set[${a[3].Token[11,:]}]
			}
		}
		if ${a.Size} >= 3 && ${a[3].StartsWith[RECENT:]}
		{
			rid:Set[${a[3].Token[2,:]}]
			rax:Set[${a[3].Token[3,:]}]
			raz:Set[${a[3].Token[4,:]}]
			rbx:Set[${a[3].Token[5,:]}]
			rbz:Set[${a[3].Token[6,:]}]
			rmax:Set[${Math.Calc[${a[3].Token[7,:]}*1000]}]
			rat:Set[TRUE]
		}
		t:Set[${Script.RunningTime}]
		ShadeLog "waiting for ${id} to land at ${tx},${tz} (gate ${gid} left ${gx},${gz} ${gmin}-${gmax} ms ago)"
		while TRUE
		{
			if ${gid} != 0
			{
				if ${Math.Distance[${Actor[id,${gid}].X},${Actor[id,${gid}].Z},${gx},${gz}]} < 1.5
					gat:Set[TRUE]
				elseif ${gat}
				{
					gat:Set[FALSE]
					gleft:Set[${Script.RunningTime}]
					ShadeLog "gate ${gid} left ${gx},${gz}"
				}
			}
			if ${rid} != 0
			{
				if ${Math.Distance[${Actor[id,${rid}].X},${Actor[id,${rid}].Z},${rax},${raz}]} < 1.5 || ${Math.Distance[${Actor[id,${rid}].X},${Actor[id,${rid}].Z},${rbx},${rbz}]} < 1.5
				{
					if !${rat}
					{
						rat:Set[TRUE]
						rarr:Set[${Script.RunningTime}]
					}
				}
				else
					rat:Set[FALSE]
			}
			if !${Actor[id,${id}](exists)} || ${Actor[id,${id}].IsDead}
			{
				ShadeLog "ABORT ${id} gone or dead"
				return
			}
			if ${Math.Distance[${Actor[id,${id}].X},${Actor[id,${id}].Z},${tx},${tz}]} < 1.5
			{
				if ${away}
				{
					; public: RECENT gate: the other roamer must be on a spot it reached under rmax ms ago
					rok:Set[TRUE]
					if ${rid} != 0
					{
						rok:Set[FALSE]
						if ${rat} && ${rarr} > 0
						{
							if ${Math.Calc[${Script.RunningTime}-${rarr}]} <= ${rmax}
								rok:Set[TRUE]
						}
					}
					if !${rok}
					{
						ShadeLog "landed but ${rid} did not just land - next landing"
						away:Set[FALSE]
						continue
					}
					if ${dag}
					{
						landT:Set[${Script.RunningTime}]
						away:Set[FALSE]
						continue
					}
					if ${gid} == 0
						break
					if ${gleft} > 0 && ${Math.Calc[${Script.RunningTime}-${gleft}]} >= ${gmin} && ${Math.Calc[${Script.RunningTime}-${gleft}]} <= ${gmax}
						break
					ShadeLog "landed but gate ${gid} at ${Actor[id,${gid}].X},${Actor[id,${gid}].Z} - next landing"
					away:Set[FALSE]
				}
				if ${landT} > 0
				{
					call DagClear ${dax} ${daz} ${dbx} ${dbz} ${dr} ${dstood} ${dt2}
					if ${Return.Equal[OK]}
						break
					if ${Math.Calc[${Script.RunningTime}-${landT}]} > ${dlate}
					{
						ShadeLog "landed but Dagnab ${Return} at ${Actor[id,${LoDagId}].X},${Actor[id,${LoDagId}].Z} - next landing"
						landT:Set[0]
						missed:Inc
						if ${dr2} > 0 && ${missed} == ${dmiss}
						{
							dr:Set[${dr2}]
							ShadeLog "${missed} landings refused - from now on Dagnab ${dr.Precision[1]} m away is enough"
						}
					}
				}
			}
			else
			{
				away:Set[TRUE]
				landT:Set[0]
			}
			if ${Math.Calc[${Script.RunningTime}-${t}]} > 900000
			{
				ShadeLog "ABORT no landing in 900 s"
				return
			}
			; public: he has been found in the lane mid-wait - never sit out a wait off camp or in combat
			if ${Me.InCombat} || ${Me.IsDead} || ${Math.Distance[${Me.X},${Me.Z},${wx},${wz}]} > 4
			{
				ShadeLog "ABORT in combat, dead or off camp while waiting"
				return
			}
			call Unhidden
			if ${Return}
			{
				ShadeLog "ABORT the sneak ended while waiting"
				return
			}
			wait 1
		}
		ShadeLog "LANDED - go"
	}

	; public: ---- legs
	variable int t0
	t0:Set[${Script.RunningTime}]
	for (i:Set[3] ; public: ${i} <= ${a.Size} ; i:Inc)
	{
		if ${a[${i}].StartsWith[RECENT:]} || ${a[${i}].StartsWith[DAG:]}
			continue
		; public: "DAGHOLD:<ax>:<az>:<bx>:<bz>:<r>" = stay put until Dagnab is r+ from both points and standing (240 s cap)
		if ${a[${i}].StartsWith[DAGHOLD:]}
		{
			t:Set[${Script.RunningTime}]
			while TRUE
			{
				call DagClear ${a[${i}].Token[2,:]} ${a[${i}].Token[3,:]} ${a[${i}].Token[4,:]} ${a[${i}].Token[5,:]} ${a[${i}].Token[6,:]} ${Math.Calc[${a[${i}].Token[7,:]}*1000]} ${Math.Calc[${a[${i}].Token[8,:]}*1000]}
				if ${Return.Equal[OK]}
					break
				if ${Me.InCombat} || ${Math.Calc[${Script.RunningTime}-${t}]} > 240000
				{
					ShadeLog "DAGHOLD stopped (${Return}) - staying put"
					return
				}
				wait 2
			}
			ShadeLog "DAGHOLD clear after ${Math.Calc[${Script.RunningTime}-${t}]} ms"
			continue
		}
		if ${a[${i}].StartsWith[LOOK:]}
		{
			Looks:Insert["${a[${i}].Token[2,:]}:${a[${i}].Token[3,:]}"]
			call Turned
			if ${Return} != 0
			{
				call Bail "${Return} has turned, it would see me"
				return
			}
			continue
		}
		; public: "HOLD:<id>:<x1>:<z1>:<x2>:<z2>:<r>" = stay put until actor id is at least r from both points (240 s cap: then stay and stop)
		if ${a[${i}].Left[4].Equal[HOLD]}
		{
			; public: initializers on declarations inside the loop came out 0, so Set them
			variable int hid
			variable float h1x
			variable float h1z
			variable float h2x
			variable float h2z
			variable float hr
			hid:Set[${a[${i}].Token[2,:]}]
			h1x:Set[${a[${i}].Token[3,:]}]
			h1z:Set[${a[${i}].Token[4,:]}]
			h2x:Set[${a[${i}].Token[5,:]}]
			h2z:Set[${a[${i}].Token[6,:]}]
			hr:Set[${a[${i}].Token[7,:]}]
			t:Set[${Script.RunningTime}]
			ShadeLog "HOLD until ${hid} is ${hr} m clear"
			while ${Math.Distance[${Actor[id,${hid}].X},${Actor[id,${hid}].Z},${h1x},${h1z}]} < ${hr} || ${Math.Distance[${Actor[id,${hid}].X},${Actor[id,${hid}].Z},${h2x},${h2z}]} < ${hr}
			{
				if ${Me.InCombat}
				{
					ShadeLog "ABORT combat while holding - staying put"
					return
				}
				call Unhidden
				if ${Return}
				{
					ShadeLog "ABORT the sneak ended while holding"
					return
				}
				if ${Math.Calc[${Script.RunningTime}-${t}]} > 240000
				{
					ShadeLog "HOLD timed out - staying put"
					return
				}
				wait 2
			}
			ShadeLog "HOLD clear after ${Math.Calc[${Script.RunningTime}-${t}]} ms (${hid} at ${Actor[id,${hid}].X},${Actor[id,${hid}].Z})"
			continue
		}
		if ${a[${i}].Left[4].Equal[KILL]}
		{
			; public: "KILL:<id>" kills that actor instead of the trigger actor
			if ${a[${i}].Length} > 5
				id:Set[${a[${i}].Token[2,:]}]
			t:Set[${Script.RunningTime}]
			close:Set[0]
			while ${Actor[id,${id}](exists)} && !${Actor[id,${id}].IsDead} && ${Actor[id,${id}].Distance} >= 2.9
			{
				if ${Me.InCombat}
				{
					call Bail "combat before the kill"
					return
				}
				call Unhidden
				if ${Return}
				{
					call Bail "the sneak ended before the kill"
					return
				}
				call Turned
				if ${Return} != 0
				{
					call Bail "${Return} has turned, it would see me"
					return
				}
				; public: a roamer that has left is never followed - following one has led him across four lanes and got him sensed
				if ${Math.Distance[${Actor[id,${id}].X},${Actor[id,${id}].Z},${sx},${sz}]} > 3
				{
					call Bail "${id} left its spot - not following it"
					return
				}
				if ${Math.Calc[${Script.RunningTime}-${t}]} > 8000
				{
					call Bail "never got within 2.9 m (${Actor[id,${id}].Distance} m)"
					return
				}
				; public: step in to the shade's OWN spot. Nav calls a goal under 2 m away "already there" and stops 1.8-1.9 m short of any
				; public: other, so a point 1 m behind it would leave him just out of reach. At once, then again each second he stands still
				; public: out of reach
				if ${close} == 0 || (!${Me.IsMoving} && ${Math.Calc[${Script.RunningTime}-${close}]} > 1000)
				{
					close:Set[${Script.RunningTime}]
					OgreBotAPI.Movement:NavTo[${Me.Name},${Actor[id,${id}].X},${Actor[id,${id}].Y},${Actor[id,${id}].Z}]
				}
				wait 1
			}
			; public: stab, give it 1 s, stab again if the shade is still up (up to 4 stabs)
			for (stab:Set[1] ; public: ${stab} <= 4 ; stab:Inc)
			{
				if ${Actor[id,${id}].IsDead} || !${Actor[id,${id}](exists)}
					break
				if ${Me.InCombat} && ${stab} > 2
					break
				if ${Math.Distance[${Actor[id,${id}].X},${Actor[id,${id}].Z},${sx},${sz}]} > 3
					break
				if ${stab} > 1
					ShadeLog "${id} still up at ${Actor[id,${id}].Distance} m - Backstab again (${stab})"
				eq2execute apply_verb ${id} Backstab
				t:Set[${Script.RunningTime}]
				while !${Actor[id,${id}].IsDead} && ${Actor[id,${id}](exists)} && ${Math.Calc[${Script.RunningTime}-${t}]} < 1000
					wait 1
			}
			if ${Actor[id,${id}](exists)} && !${Actor[id,${id}].IsDead}
			{
				call Bail "no kill after ${Math.Calc[${stab}-1].Int} Backstab(s)"
				return
			}
			ShadeLog "KILLED ${id} at +${Math.Calc[${Script.RunningTime}-${t0}]} ms"
			continue
		}
		sx:Set[${a[${i}].Token[1,:]}]
		sz:Set[${a[${i}].Token[3,:]}]
		if ${i} == ${a.Size}
			call Leg "${a[${i}]}" TRUE
		else
			call Leg "${a[${i}]}" FALSE
		if ${Return.Equal[BAIL]}
			return
	}
	ShadeLog "DONE in ${Math.Calc[${Script.RunningTime}-${t0}]} ms"
}

function Leg(string p, bool last)
{
	variable float x=${p.Token[1,:]}
	variable float y=${p.Token[2,:]}
	variable float z=${p.Token[3,:]}
	variable float near=2.5
	variable int t=${Script.RunningTime}
	OgreBotAPI.Movement:NavTo[${Me.Name},${x},${y},${z}]
	while ${Math.Distance[${Me.X},${Me.Z},${x},${z}]} >= ${near}
	{
		if ${Me.InCombat} && !${last}
		{
			call Bail "combat on the way to ${p}"
			return BAIL
		}
		if !${last}
		{
			call Unhidden
			if ${Return}
			{
				call Bail "the sneak ended on the way to ${p}"
				return BAIL
			}
			call Turned
			if ${Return} != 0
			{
				call Bail "${Return} has turned, it would see me"
				return BAIL
			}
		}
		if ${Math.Calc[${Script.RunningTime}-${t}]} > 9000
		{
			ShadeLog "STUCK on the way to ${p} (bot paused?)"
			if !${last}
			{
				call Bail "stuck"
				return BAIL
			}
			return BAIL
		}
		wait 1
	}
	return OK
}

; public: TRUE = he is not sneaking any more (looked at twice, 0.2 s apart)
function Unhidden()
{
	if ${Me.IsStealthed}
		return FALSE
	wait 2
	if ${Me.IsStealthed}
		return FALSE
	return TRUE
}

; public: the first live shade of Looks that stands turned more than 40 degrees from its heading, 0 = none
function Turned()
{
	variable int i
	variable int id
	variable float off
	for (i:Set[1] ; public: ${i} <= ${Looks.Used} ; i:Inc)
	{
		id:Set[${Looks[${i}].Token[1,:]}]
		if !${Actor[id,${id}](exists)} || ${Actor[id,${id}].IsDead}
			continue
		off:Set[${Math.Abs[${Math.Calc[${Actor[id,${id}].Heading}-${Looks[${i}].Token[2,:]}]}]}]
		if ${off} > 180
			off:Set[${Math.Calc[360-${off}]}]
		if ${off} > 40
			return ${id}
	}
	return 0
}

function Bail(string why)
{
	ShadeLog "ABORT ${why} - back to camp ${Camp}"
	OgreBotAPI.Movement:NavTo[${Me.Name},${Camp.Token[1,:]},${Camp.Token[2,:]},${Camp.Token[3,:]}]
}

; public: (DAG, DAGHOLD and this: only the last shade used them, and it is not stabbed in the room any more. They go once that has worked)
; public: OK = Dagnab is r+ from both points, standing, and (maxStood > 0) stopped at most maxStood ms ago
; public: Dagnab's loop is fixed (148 s, 134-155); the safe window is timed from when he LEAVES his
; public: close stop (-100.22,-280.57). t1-t2 ms after leaving, plus r m from both route points. t2 0 = the two checks before it only.
; public: And he must have JUST stopped. The distance alone can be taken while he walks: it has said go at
; public: 19 m, and he stopped 11 m from the route a second later and woke up. Every stop on ten tracks (213 full ones) lasted 10.1 s or more and the crossing
; public: takes about 5 s, so a stop at most 4 s old covers it. The stop he was already on when the watch began has an unknown age: his next one.
function DagClear(float ax, float az, float bx, float bz, float r, int t1, int t2)
{
	variable int since
	if !${Script[lo_dagnab_watch](exists)} || !${LoDagId(exists)}
		return NOWATCH
	if ${LoDagId} == 0
		return OK
	if ${Math.Distance[${Actor[id,${LoDagId}].X},${Actor[id,${LoDagId}].Z},${ax},${az}]} < ${r} || ${Math.Distance[${Actor[id,${LoDagId}].X},${Actor[id,${LoDagId}].Z},${bx},${bz}]} < ${r}
		return NEAR
	if ${LoDagStopT} == 0
		return WALKING
	if ${Math.Calc[${LavishScript.RunningTime}-${LoDagStopT}]} > 4000
		return "ABOUT TO WALK"
	if ${t2} == 0
		return OK
	if ${LoDagLeftNearT} == 0
		return NOLEAVE
	since:Set[${Math.Calc[${LavishScript.RunningTime}-${LoDagLeftNearT}]}]
	if ${since} < ${t1}
		return EARLY
	if ${since} > ${t2}
		return LATE
	return OK
}
