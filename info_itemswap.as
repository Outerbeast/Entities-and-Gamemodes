/* 

	info_itemswap - Custom entity that automatically swaps weapons and ammo in the player's loadout and placed in the world.
    by Outerbeast

    Installation:-
    - Place in scripts/maps/<your map folder>/
    - Add:
    map_script info_itemswap
    to your map cfg
	
    OR
	
    - Add:
    #include "info_itemswap"
	to your main map script header
	
    OR
	
    - Create a trigger_script with these keys set in your map:
    "classname" "trigger_script"
    "m_iszScriptFile" "info_itemswap"
	
	OR (recommended)
	
	- Add:
    #include "info_itemswap"
	to your main map script header (recommended at the bottom of all the #include
	- Add to the map .cfg file AFTER the map_script line:
	as_command itemswap weapon_default,weapon_swap1;weapon_swap2
	
	example: as_command itemswap weapon_crowbar,weapon_shovel;weapon_pipewrench


    Usage:
	- The keyvalues simply follow this format: 
	"<old item classname>" for the key
	"<new item classname>" for the value
	
    Below is an example which swaps the mp5 to m16:
    "weapon_9mmAR" "weapon_m16"
	
    You can add as many weapons and ammo types as you want.
    Removing this entity, via killtarget, will disable swapping, but it will not undo swaps that have already been done.

    Template entity:
    !!EPAIRS
    "classname" "info_itemswap"
    "weapon_9mmAR" "weapon_m16"
    "ammo_9mmAR" "ammo_556clip"
    "weapon_crossbow" "weapon_sniperrifle"
    "ammo_crossbow" "ammo_762"
	
	If you don't want to use the entity and simply wish to make the item swapping for all maps, you can use the function "ItemSwap" in MapInit
    "bool ItemSwap(dictionary dictItems)"
    function recieves a dictionary object following the same format as the entity keyvalues.
	
	Example:
	    dictionary dictGuns = {
		{ "weapon_crowbar",	"weapon_knife;weapon_pipewrench"	},
        { "weapon_displacer",	"weapon_redeemer	}
    };
    ItemSwap( dictGuns );


    Important for swapping items from the map cfg:
    - Nothing needs to be called in MapInit.
	- Lines are written without spaces.
	- weapon_9mmAR, ammo_9mmAR and ammo_ARgrenades (the only classnames with capital letters) can also be written in lowercase. But any custom weapons have to be written with their correct upper/lowercasing
    - If the same item is written in more than one line, the new items of all the lines are put together in one random pick.
    - All the cfg lines end up in one single info_itemswap entity, because the script only supports one list of swaps at a time
    - Don't combine this with an info_itemswap placed in the map or with the ItemSwap function on the same map
	
*/

enum infoitemswapflags
{
    SF_INVERT_FILTER = 1 << 0
};

bool blInfoItemSwapRegistered = RegisterInfoItemSwap();

bool RegisterInfoItemSwap()
{
    g_CustomEntityFuncs.RegisterCustomEntity( "info_itemswap", "info_itemswap" );
    return g_CustomEntityFuncs.IsCustomEntity( "info_itemswap" );
}
// Swap items globally, call in MapInit
bool ItemSwap(dictionary dictItems)
{
    if( !g_CustomEntityFuncs.IsCustomEntity( "info_itemswap" ) )
        return false;

    return g_EntityFuncs.CreateEntity( "info_itemswap", dictItems ) !is null;
}
// The game accepts "weapon_9mmar" as well as "weapon_9mmAR", but the script and the game's own remapping of the player's starting weapons compare classnames exactly.
// These are the only classnames with capital letters, so they are always converted to their real spelling. Any other classname is returned as it is
string ItemSwapClassname(const string& in strClassname)
{
    if( strClassname == "weapon_9mmar" )
        return "weapon_9mmAR";

    if( strClassname == "ammo_9mmar" )
        return "ammo_9mmAR";

    if( strClassname == "ammo_argrenades" )
        return "ammo_ARgrenades";

    return strClassname;
}
// Swaps written in the map cfg with "as_command itemswap <old item>,<new item>"
dictionary dictCfgItemSwaps;    // old item -> every new item written for it so far, joined with ";"
EHandle hCfgItemSwap;           // the one info_itemswap entity that holds the cfg swaps
// Gives one swap to the cfg entity, creating the entity with the first one
void ApplyCfgItemSwap(const string& in strFrom, const string& in strTo)
{
    if( !hCfgItemSwap )
    {
        dictionary dictFirst;
        dictFirst[strFrom] = strTo;
        hCfgItemSwap = g_EntityFuncs.CreateEntity( "info_itemswap", dictFirst );
        return;
    }

    info_itemswap@ pSwap = cast<info_itemswap@>( CastToScriptClass( hCfgItemSwap.GetEntity() ) );

    if( pSwap !is null )
        pSwap.AddSwap( strFrom, strTo );
}
// Adds one "old item,new item" entry. Returns false if the entry doesn't have 2 fields
bool AddCfgItemSwap(const string& in strEntry)
{
    const array<string> STR_FIELDS = strEntry.Split( "," );

    if( STR_FIELDS.length() != 2 )
        return false;

    string strFrom = STR_FIELDS[0];
    string strTo = STR_FIELDS[1];
    strFrom.Trim();
    strTo.Trim();

    if( strFrom == "" || strTo == "" )
        return false;
    // Same old item written in more than one line: the new items are added to the ones already there
    const string strKey = ItemSwapClassname( strFrom );
    string strPrevious;

    if( dictCfgItemSwaps.get( strKey, strPrevious ) )
        strTo = strPrevious + ";" + strTo;

    dictCfgItemSwaps[strKey] = strTo;
    ApplyCfgItemSwap( strKey, strTo );

    return true;
}
// Runs every time a "as_command itemswap ..." line is executed by the cfg
void ItemSwapAddCallback(const CCommand@ args)
{
    string strEntry;
    // Argument 0 is the command name. Everything after it is joined back together, in case the line had spaces
    for( int i = 1; i < args.ArgC(); i++ )
        strEntry += args.Arg( i );

    if( strEntry != "" )
        AddCfgItemSwap( strEntry ); // returns false for a badly written line, which is simply skipped
}

CConCommand cmdItemSwapAdd( "itemswap", "Adds an item swap: itemswap <old item classname>,<new item classname>[;<another new item for a random pick>]", @ItemSwapAddCallback );

final class info_itemswap : ScriptBaseEntity
{
    private array<ItemMapping@> IM_ITEMS;
    private dictionary dictRandItemsTable;

    bool KeyValue(const string& in szKey, const string& in szValue)
    {
        if( IM_ITEMS.findByRef( ItemMapping( szKey, szValue ) ) < 0 )
            IM_ITEMS.insertLast( ItemMapping( ItemSwapClassname( szKey ), szValue ) );
        else
            return BaseClass.KeyValue( szKey, szValue );

        return true;
    }

    // The body of the Precache loop, moved here unchanged so AddSwap can reuse it
    private void PrepareMapping(uint w)
    {
        if( IM_ITEMS[w].get_To() == "" )
            return;
        // handle randomised to-mappings for ItemMapping
        if( IM_ITEMS[w].get_To().Find( ";" ) != String::INVALID_INDEX )
        {
            array<string> randSelection = IM_ITEMS[w].get_To().Split( ";" );

            if( randSelection.length() > 0 )
            {
                dictRandItemsTable[IM_ITEMS[w].get_From()] = randSelection;
                @IM_ITEMS[w] = ItemMapping( IM_ITEMS[w].get_From(), randSelection[Math.RandomLong( 0, randSelection.length() - 1 )] );
            }
        }
        // Probably unecessary.
        g_Game.PrecacheOther( IM_ITEMS[w].get_To() );
    }

    void Precache()
    {   
        for( uint w = 0; w < IM_ITEMS.length(); w++ )
            PrepareMapping( w );

        BaseClass.Precache();
    }

    // Adds one mapping after the entity has spawned, used for the swaps that the map cfg sends. If the old item already has a mapping it is replaced,
    // so an item never ends up with two mappings (SwapItem would swap it twice)
    void AddSwap(const string& in strFromIn, const string& in strTo)
    {
        const string strFrom = ItemSwapClassname( strFromIn );
        int iIndex = -1;

        for( uint w = 0; w < IM_ITEMS.length(); w++ )
        {
            if( IM_ITEMS[w].get_From() == strFrom )
            {
                iIndex = w;
                break;
            }
        }

        if( iIndex >= 0 )
            @IM_ITEMS[iIndex] = ItemMapping( strFrom, strTo );
        else
        {
            IM_ITEMS.insertLast( ItemMapping( strFrom, strTo ) );
            iIndex = IM_ITEMS.length() - 1;
        }

        PrepareMapping( iIndex );
        g_ClassicMode.SetItemMappings( @IM_ITEMS );
    }

    void Spawn()
    {
        self.Precache();

        self.pev.movetype   = MOVETYPE_NONE;
        self.pev.solid      = SOLID_NOT;
        self.pev.effects    |= EF_NODRAW;
        g_EntityFuncs.SetOrigin( self, self.pev.origin );

        g_ClassicMode.SetItemMappings( @IM_ITEMS );
        g_ClassicMode.ForceItemRemap( g_Hooks.RegisterHook( Hooks::PickupObject::Materialize, MaterializeHook( this.SwapItem ) ) );

        BaseClass.Spawn();
    }

    bool CanReplace(string strTargetname)
    {
        if( self.pev.target == "" )
            return true;

        return !self.pev.SpawnFlagBitSet( SF_INVERT_FILTER ) ? self.pev.target == strTargetname : self.pev.target != strTargetname;
    }

    HookReturnCode SwapItem(CBaseEntity@ pOldItem)
    {
        if( pOldItem is null || !CanReplace( pOldItem.GetTargetname() ) ) 
            return HOOK_CONTINUE;

        const string strOldClassname = ItemSwapClassname( pOldItem.GetClassname() );

        for( uint w = 0; w < IM_ITEMS.length(); w++ )
        {
            if( strOldClassname != IM_ITEMS[w].get_From() || IM_ITEMS[w].get_To() == "" )
                continue;

            string strNewItem = IM_ITEMS[w].get_To();
            // handle randomised to-mappings for spawned items
            if( dictRandItemsTable.exists( strOldClassname ) )
            {
                array<string> randSelection = cast<array<string>>( dictRandItemsTable[strOldClassname] );

                if( randSelection.length() > 0 )
                    strNewItem = randSelection[Math.RandomLong( 0, randSelection.length() - 1 )];
            }

            CBaseEntity@ pNewItem = g_EntityFuncs.Create( strNewItem, pOldItem.pev.origin, pOldItem.pev.angles, true );

            if( pNewItem is null ) 
                continue;

            pNewItem.pev.spawnflags = pOldItem.pev.spawnflags;
            pNewItem.pev.movetype = pOldItem.pev.movetype;
            pNewItem.pev.rendermode = pNewItem.m_iOriginalRenderMode = pOldItem.m_iOriginalRenderMode;
            pNewItem.pev.renderfx = pNewItem.m_iOriginalRenderFX = pOldItem.m_iOriginalRenderFX;
            pNewItem.pev.renderamt = pNewItem.m_flOriginalRenderAmount = pOldItem.m_flOriginalRenderAmount;
            pNewItem.pev.rendercolor = pNewItem.m_vecOriginalRenderColor = pOldItem.m_vecOriginalRenderColor;

            if( pOldItem.GetTargetname() != "" )
                pNewItem.pev.targetname = pOldItem.GetTargetname();

            if( pOldItem.pev.target != "" )
                pNewItem.pev.target = pOldItem.pev.target;

            if( pOldItem.pev.netname != "" )
                pNewItem.pev.netname = pOldItem.pev.netname;

            CBasePlayerWeapon@
                pOldWeapon = cast<CBasePlayerWeapon@>( pOldItem ), 
                pNewWeapon = cast<CBasePlayerWeapon@>( pNewItem );

            if( pOldWeapon !is null && pNewWeapon !is null )
            {
                pNewWeapon.m_flDelay = pOldWeapon.m_flDelay;
                pNewWeapon.m_bExclusiveHold = pOldWeapon.m_bExclusiveHold;

                if( pOldWeapon.m_iszKillTarget != "" )
                    pNewWeapon.m_iszKillTarget = pOldWeapon.m_iszKillTarget;
            }

            if( g_EntityFuncs.DispatchSpawn( pNewItem.edict() ) < 0 )
                continue;

            g_EntityFuncs.Remove( pOldItem );
        }
        
        return HOOK_CONTINUE;
    }

    void UpdateOnRemove()
    {
        g_Hooks.RemoveHook( Hooks::PickupObject::Materialize, MaterializeHook( this.SwapItem ) );
        g_ClassicMode.SetItemMappings( null );
    }
};
