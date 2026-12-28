; public: lo_cs_restore.iss - put named cast stack entries back to their SAVED on/off state.
; public: Fight files turn entries off by name and then on again by name, which also turns on
; public: entries of the same name that the profile keeps off (castStack set changes every
; public: entry with that name and the bot does not restore it). Run from a fight file:
; public: {"do":"raw","command":"run \"Ogre/EQ2/IC/default/Descent to Val'Zyroth/scripts/lo_cs_restore\" \"Cure Magic\" \"Crusader's Judgement\""}
function main(... names)
{
	variable int i
	variable int a
	variable int n=${OgreBotAPI.CastStack.EntryCount}
	for (a:Set[1] ; public: ${a}<=${names.Size} ; a:Inc)
	{
		for (i:Set[1] ; public: ${i}<=${n} ; i:Inc)
		{
			if !${OgreBotAPI.CastStack.Entry[${i}].Name.Equal["${names[${a}]}"]}
				continue
			if ${OgreBotAPI.CastStack.Entry[${i}].IsSavedAsEnabled} && !${OgreBotAPI.CastStack.Entry[${i}].IsEnabled}
				OgreBotAPI.CastStack.Entry[${i}]:Enable
			elseif !${OgreBotAPI.CastStack.Entry[${i}].IsSavedAsEnabled} && ${OgreBotAPI.CastStack.Entry[${i}].IsEnabled}
				OgreBotAPI.CastStack.Entry[${i}]:Disable
		}
	}
}
