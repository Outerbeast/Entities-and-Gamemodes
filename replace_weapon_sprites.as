/* Script to override hud sprites for weapons with your custom ones

USAGE:

.CFG METHOD (RECOMMENDED):

1- #include this script in your main script (preferably at the bottom of the rest of the #includes)

2- In the map .cfg, AFTER the map_script line (preferably bottom of the file), add one line per sprite replacement like so:

as_command rws_add <base folder> <sprite1> <weapon txt file>
as_command rws_add <base folder> <sprite2> <weapon txt file>

Example:
as_command rws_add borgcube dktag/640hud1 weapon_crowbar
as_command rws_add borgcube dktag/640hud4 weapon_crowbar

This replaces crowbars huds with "sprites/borgcube/weapon_crowbar.txt"
And precaches the required sprites from that txt file: "borgcube/dktag/640hud1.spr" and "borgcube/dktag/640hud4.spr"

- First parameter: base folder, relative to "sprites/", you can put "-" if you're not using it or want to specify specific folders in the other 2 parameters
- Second parameter: One of the .spr files required, each relative to the base folder (subfolders allowed, e.g. "basefolder/huehue/640hud1" if you have the basefolder blank or "huehue/640hud1" for a subfolder from the base folder)
- Final parameter: the weapon .txt file, relative to the base folder (same as before).

Use a single "-" for "no base folder". Useful when you have sprites and .txt files in different folders. Example:
as_command rws_add - ins2/melee_shovel scmod/bg/wpn/undead/weapon_pipewrench

3- The lines can be repeated as many times as needed to form a list, each one is added to the previous ones
If two lines use the same weapon, all the listed sprites in those lines are precached, but the last weapon_.txt wins for the replacing rules


SCRIPT METHOD:

1- Call this code in MapInit block in your map script:

REPLACE_WEAPON_SPRITES::SetReplacements( "path/to/basefolder", "hudsprite01;subfolder/hudsprite02", "subfolder/weapon_balls;../weapon_pants;weapon_penis" );

Example:
REPLACE_WEAPON_SPRITES::SetReplacements( "scmod/bg/wpn", "640hud1;demon/640hud4;special/phaser640hud2;phaser640hud5", "borg/weapon_crowbar;demon/weapon_gauss" );

2- You can call SetReplacements as many times as you like in MapInit, one call per weapon or group of weapons. Each call ADDS to the previous ones.
If the same weapon classname is set in more than one call, the latest call wins.


NOTES: 
1- The sprite paths written INSIDE the weapon .txt files (of the Final parameter) are not touched by this script, they must point to the right .spr yourself and those are what you point to in the Second parameter.
2- If for some reason you want to disable sprites being replaced for certain maps, use this cvar followed by a semicolon seperated list of weapons you want ignored (inside the .cfg files of the maps):

as_command rws_ignore_weapons weapon_balls;weapon_pants;weapon_...

*/

CCVar cvarIgnoreWeaponSprReplacement( "rws_ignore_weapons", "", "Prevent this weapon from getting custom sprites in this map", ConCommandFlag::AdminOnly );

CConCommand cmdAddReplacement( "rws_add", "Adds a weapon hud replacement: rws_add <base folder>,<sprites separated by ;>,<weapon txts separated by ;>", @REPLACE_WEAPON_SPRITES::RwsAddCallback );

namespace REPLACE_WEAPON_SPRITES
{

	array<string> STR_WEAPONS;      // classnames, e.g. "weapon_crowbar"
	array<string> STR_WEAPON_PATHS; // matching paths relative to "sprites/", without extension, e.g. "customfolder/weapon_crowbar"

	bool blHooksRegistered = false;

	// The game accepts "weapon_9mmar" as well as "weapon_9mmAR", but as text they are different, so a weapon spelled in lowercase never matched the list.
	// This is the only weapon classname with capital letters. Any spelling of it is converted to the real one, any other classname is returned as it is
	const string CN_SMG = "weapon_9mmAR";

	string WeaponClassname(const string& in strClassname)
	{
		// ICompare compares without caring about letter case and doesn't change either string
		if( strClassname.ICompare( CN_SMG ) == 0 )
			return CN_SMG;

		return strClassname;
	}

	void SetReplacements(string strRootIn = "", string strHudSprs = "", string strWeapons = "")
	{
		if( strHudSprs == "" || strWeapons == "" )
			return;

		const string strDirPath = strRootIn == "" ? "" : strRootIn + "/";
		const array<string> STR_HUD_SPRS = strHudSprs.Split( ";" );
		const array<string> STR_WPN_ENTRIES = strWeapons.Split( ";" );

		if( STR_HUD_SPRS.length() < 1 || STR_WPN_ENTRIES.length() < 1 )
			return;

		for( uint i = 0; i < STR_HUD_SPRS.length(); i++ )
		{
			if( STR_HUD_SPRS[i] == "" )
				continue;

			g_Game.PrecacheModel( "sprites/" + strDirPath + STR_HUD_SPRS[i] + ".spr" );
			g_Game.PrecacheGeneric( "sprites/" + strDirPath + STR_HUD_SPRS[i] + ".spr" );
		}

		for( uint j = 0; j < STR_WPN_ENTRIES.length(); j++ )
		{
			if( STR_WPN_ENTRIES[j] == "" )
				continue;

			// Classname is the last segment of the entry
			const array<string> STR_PARTS = STR_WPN_ENTRIES[j].Split( "/" );
			
			const string strClassname = WeaponClassname( STR_PARTS[STR_PARTS.length() - 1] );			

			if( strClassname == "" )
				continue;

			const string strFullPath = strDirPath + STR_WPN_ENTRIES[j];

			const int iExisting = STR_WEAPONS.find( strClassname );

			if( iExisting >= 0 )
				STR_WEAPON_PATHS[iExisting] = strFullPath; // same weapon set again: latest call wins
			else
			{
				STR_WEAPONS.insertLast( strClassname );
				STR_WEAPON_PATHS.insertLast( strFullPath );
			}

			g_Game.PrecacheGeneric( "sprites/" + strFullPath + ".txt" );
		}

		if( blHooksRegistered )
			return;

		blHooksRegistered =  
        g_Hooks.RegisterHook( Hooks::Player::PlayerSpawn, PlayerJoined ) &&
        g_Hooks.RegisterHook( Hooks::Player::ClientPutInServer, PlayerJoined ) &&
        g_Hooks.RegisterHook( Hooks::PickupObject::CanCollect, CanCollectWeapon ) &&
        g_Hooks.RegisterHook( Hooks::PickupObject::Collected, ItemCollected );
	}

	// True if the weapon is in the rws_ignore_weapons list
	bool IsIgnored(const string& in strClassname)
	{
		return cvarIgnoreWeaponSprReplacement.GetString() != "" && cvarIgnoreWeaponSprReplacement.GetString().Split( ";" ).find( strClassname ) >= 0;
	}

	// Loads the replacement hud on a weapon the player holds. Used for weapons the player already has when spawning, and after a pickup (see ItemCollected)
	void ChangeWpnHudSpr(EHandle hPlayer, EHandle hWeapon)
	{
		if( !hPlayer || !hWeapon )
			return;

		CBasePlayerWeapon@ pWeapon = cast<CBasePlayerWeapon@>( hWeapon.GetEntity() );

		if( pWeapon is null )
			return;

		const int iIndex = STR_WEAPONS.find( WeaponClassname( pWeapon.GetClassname() ) );

		if( iIndex >= 0 )
		{
			if( IsIgnored( pWeapon.GetClassname() ) )
				return;

			pWeapon.LoadSprites( cast<CBasePlayer@>( hPlayer.GetEntity() ), STR_WEAPON_PATHS[iIndex] );
		}
	}
	
	HookReturnCode PlayerJoined(CBasePlayer@ pPlayer)
	{
		if( pPlayer is null )
			return HOOK_CONTINUE;
		// !-BUG-!: HasNamedPlayerItem handle is not valid when the player spawns (assuming), must get it a millisecond later
		for( uint i = 0; i < STR_WEAPONS.length(); i++ )
			g_Scheduler.SetTimeout( "ChangeWpnHudSpr", 0.5f, EHandle( pPlayer ), EHandle( pPlayer.HasNamedPlayerItem( STR_WEAPONS[i] ) ) );

		return HOOK_CONTINUE;
	}

	// Runs right before a player collects a pickup. For a listed weapon, the engine's own CustomSpriteDir keyvalue is cleared.
	// Weapons that had CustomSpriteDir set in the map used to end up with a broken sprite. With the keyvalue empty the engine doesn't load a hud or loads the default from the sprites folder so it is ignored and the script's replacement is loaded succesfully 
	// On weapons that never had the keyvalue this changes nothing. Use rws_ignore_weapons for weapons that must keep the CustomSpriteDir hud.
	HookReturnCode CanCollectWeapon(CBaseEntity@ pPickup, CBaseEntity@ pOther, bool& out bResult)
	{
		if( pPickup is null || pOther is null || !pOther.IsPlayer() || cast<CBasePlayerWeapon@>( pPickup ) is null )
			return HOOK_CONTINUE;

		const string strClassname = pPickup.GetClassname();		

		if( STR_WEAPONS.find( WeaponClassname( strClassname ) ) < 0 || IsIgnored( strClassname ) )
			return HOOK_CONTINUE;

		g_EntityFuncs.DispatchKeyValue( pPickup.edict(), "CustomSpriteDir", "" );

		return HOOK_CONTINUE; // Not handled by us: the pickup goes ahead as usual
	}

	// Runs after a player collected a pickup. Loads the replacement hud on the weapon, the way the script always did. Maps made with the old versions of this script keep working, including weapons that never had CustomSpriteDir set
	HookReturnCode ItemCollected(CBaseEntity@ pPickup, CBaseEntity@ pOther)
	{
		if( pPickup is null || pOther is null || !pOther.IsPlayer() || cast<CBasePlayerWeapon@>( pPickup ) is null )
			return HOOK_CONTINUE;

		ChangeWpnHudSpr( pOther, pPickup );

		return HOOK_CONTINUE;
	}
	
	// Replacements defined in the map cfg (rws_add) 
	// ===================================== 

	// Turns one "base,sprites,weapons" entry into a SetReplacements call. Returns false if the entry doesn't have 3 fields
	
	bool AddEntry(const string& in strEntry)
	{
		const array<string> STR_FIELDS = strEntry.Split( "," );

		if( STR_FIELDS.length() != 3 )
			return false;

		string strBase = STR_FIELDS[0];
		string strSprs = STR_FIELDS[1];
		string strWpns = STR_FIELDS[2];
		strBase.Trim();
		strSprs.Trim();
		strWpns.Trim();
		strBase.Trim();
		if( strBase == "-" || strBase == "" || strBase == " " )
		strBase = "";
	
		SetReplacements( strBase, strSprs, strWpns );

		return true;
	}
	
	// Runs every time a "as_command rws_add ..." line is executed by the cfg. The replacement is applied right away
	void RwsAddCallback(const CCommand@ args)
	{
		if( args.ArgC() < 4 )
		{
			return;
		}

		string strBase = args.Arg( 1 );
		string strSprs = args.Arg( 2 );
		string strWpns = args.Arg( 3 );

		if( strBase == "-" ) strBase = "";
		
		SetReplacements( strBase, strSprs, strWpns );
	}
	
}

/* Special thanks to:
KernCore for scripting support */
