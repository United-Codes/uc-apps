  CREATE OR REPLACE EDITIONABLE PACKAGE "RWS_REST_WS" authid current_user as
--------------------------------------------------------------------------------
-- RWS_REST_WS
--
-- Purpose: Manage ORDS REST services from the REST Workshop application.
-- Notes: This API is unsupported.
-- Minimum ORDS version: 26.2.0.
-- Created: 10/27/2026 by dgault.
--------------------------------------------------------------------------------

    -- ------------------------------------------------------------------
    --
    --  Naming Standards:
    --    c_<>     Constants
    --    g_<>     Package Globals
    --    gc_<>    Global Constants
    --    p_<>     Parameters
    --    l_<>     Local Variables
    --    ex_      User defined Exceptions
    --    r_<>     Records
    --    cs_<>    Cursors
    --    csp_<>   Cursor Parameters
    --    <>_t     Types
    --    <>_o     Object Types
    --
    -----------------------------------------------------------------------

    -----------------------------------------------------------------------
    -- Public constants
    -----------------------------------------------------------------------
    gc_ords_major constant number := 26;
    gc_ords_minor constant number := 2;
    gc_ords_patch constant number := 0;

    -----------------------------------------------------------------------
    -- Public methods
    -----------------------------------------------------------------------

    ---------------------------------------------------------------------
    --< CREATE_PUBLIC_SYNONYM >
    ---------------------------------------------------------------------
    -- Purpose: Create the public RWS_REST_WS synonym for this package.
    -- Errors: Raises an error unless called by the package owner; raises an
    --         error if the public synonym name already points elsewhere.
    procedure create_public_synonym;

    ---------------------------------------------------------------------
    --< DROP_PUBLIC_SYNONYM >
    ---------------------------------------------------------------------
    -- Purpose: Drop this package owner's public RWS_REST_WS synonym.
    -- Errors: Raises an error unless called by the package owner; raises an
    --         error if the public synonym name points to another object.
    procedure drop_public_synonym;

    ---------------------------------------------------------------------
    --< PROCESS_REST_WS_REQUEST >
    ---------------------------------------------------------------------
    -- Purpose: Process a REST Workshop request in the current APEX session.
    -- Parameters:
    --   P_REQUEST  Request operation and submitted values.
    --   P_PARSE_AS Current application parsing schema.
    procedure process_rest_ws_request (
        p_request  in varchar2,
        p_parse_as in varchar2
    );

    ---------------------------------------------------------------------
    --< GET_SCHEMA_ALIAS >
    ---------------------------------------------------------------------
    -- Purpose: Return the ORDS URL mapping pattern for a schema.
    -- Parameters:
    --   P_SCHEMA Current application parsing schema.
    -- Returns: Alias pattern, NULL when ORDS is not enabled, or an error marker.
    function get_schema_alias (
        p_schema in varchar2
    ) return varchar2;

    ---------------------------------------------------------------------
    --< SCHEMA_IS_ORDS_ENABLED >
    ---------------------------------------------------------------------
    -- Purpose: Check whether ORDS is enabled for a schema.
    -- Parameters:
    --   P_SCHEMA Current application parsing schema.
    -- Returns: 'TRUE', 'FALSE', or an error marker.
    function schema_is_ords_enabled (
        p_schema in varchar2
    ) return varchar2;

    ---------------------------------------------------------------------
    --< GET_ENABLED_OBJECT >
    ---------------------------------------------------------------------
    -- Purpose: Return ORDS settings for an enabled object.
    -- Parameters:
    --   P_SCHEMA Current application parsing schema.
    --   P_OBJECT Object name.
    -- Returns: Alias, status, and authentication setting; '::' when absent.
    function get_enabled_object (
        p_schema in varchar2,
        p_object in varchar2
    ) return varchar2;

    ---------------------------------------------------------------------
    --< ENABLE_OBJECT >
    ---------------------------------------------------------------------
    -- Purpose: Enable or disable REST access to an object in the parsing schema.
    -- Parameters:
    --   P_ENABLED        Whether REST access is enabled.
    --   P_SCHEMA         Current application parsing schema.
    --   P_OBJECT         Object name.
    --   P_OBJECT_TYPE    ORDS object type.
    --   P_OBJECT_ALIAS   Object alias.
    --   P_AUTO_REST_AUTH Whether ORDS automatic REST authorization is enabled.
    procedure enable_object (
        p_enabled        in varchar2 default 'TRUE',
        p_schema         in varchar2,
        p_object         in varchar2,
        p_object_type    in varchar2,
        p_object_alias   in varchar2,
        p_auto_rest_auth in varchar2 default 'TRUE'
    );

    ---------------------------------------------------------------------
    --< ENABLE_SCHEMA >
    ---------------------------------------------------------------------
    -- Purpose: Enable or disable ORDS access and configure schema mapping.
    -- Parameters:
    --   P_SCHEMA             Current application parsing schema.
    --   P_ENABLE_ACCESS      Whether schema access is enabled.
    --   P_SCHEMA_ALIAS       URL mapping pattern.
    --   P_AUTH_REQUIRED      Whether automatic REST authorization is enabled.
    --   P_UPD_WS_PATH_PREFIX Whether to update the default schema path prefix.
    procedure enable_schema (
        p_schema             in varchar2,
        p_enable_access      in boolean,
        p_schema_alias       in varchar2,
        p_auth_required      in boolean,
        p_upd_ws_path_prefix in boolean
    );

    ---------------------------------------------------------------------
    --< DROP_REST >
    ---------------------------------------------------------------------
    -- Purpose: Disable ORDS access and remove REST definitions for the schema.
    -- Parameters:
    --   P_SCHEMA Current application parsing schema.
    procedure drop_rest (
        p_schema in varchar2
    );

    ---------------------------------------------------------------------
    --< ORDS_REPO_PRESENT >
    ---------------------------------------------------------------------
    -- Purpose: Check whether the ORDS metadata package is present.
    -- Returns: 'TRUE' or 'FALSE'.
    function ords_repo_present return varchar2;

    ---------------------------------------------------------------------
    --< ORDS_MIN_VER_MET >
    ---------------------------------------------------------------------
    -- Purpose: Check whether the installed ORDS version is 26.2.0 or later.
    -- Parameters:
    --   P_CURRENT_VERSION Installed ORDS version.
    -- Returns: 'TRUE' or 'FALSE'.
    function ords_min_ver_met (
        p_current_version in varchar2
    ) return varchar2;

    ---------------------------------------------------------------------
    --< MODULE_IS_PROTECTED >
    ---------------------------------------------------------------------
    -- Purpose: Determine the protection coverage of a module's routes.
    -- Parameters:
    --   P_MODULE_ID Module collection identifier.
    -- Returns: 'F' fully protected, 'P' partially protected, or 'N' unprotected.
    function module_is_protected (
        p_module_id in number
    ) return varchar2;

    ---------------------------------------------------------------------
    --< TEMPLATE_IS_PROTECTED >
    ---------------------------------------------------------------------
    -- Purpose: Determine the protection coverage of a template route.
    -- Parameters:
    --   P_TEMPLATE_ID Template collection identifier.
    -- Returns: 'F' fully protected, 'P' partially protected, or 'N' unprotected.
    function template_is_protected (
        p_template_id in number
    ) return varchar2;

    ---------------------------------------------------------------------
    --< GET_DB_TYPE >
    ---------------------------------------------------------------------
    -- Purpose: Return the current database container type.
    -- Returns: 'CDB', 'PDB$SEED', 'PDB', or 'NONE'.
    function get_db_type return varchar2;

    ---------------------------------------------------------------------
    --< GET_ORDS_VERSION >
    ---------------------------------------------------------------------
    -- Purpose: Return the installed ORDS version for the parsing schema.
    -- Parameters:
    --   P_PARSE_AS Current application parsing schema.
    -- Returns: Installed version, or '0.0.0.0.0.0' when unavailable.
    function get_ords_version (
        p_parse_as in varchar2
    ) return varchar2;

    ---------------------------------------------------------------------
    --< VALIDATE_URI >
    ---------------------------------------------------------------------
    -- Purpose: Validate an ORDS URI template or route pattern.
    -- Parameters:
    --   P_URI_TEMPLATE URI template or route pattern to validate.
    -- Returns: Validation messages, or NULL when valid.
    function validate_uri (
        p_uri_template in varchar2
    ) return varchar2;

    ---------------------------------------------------------------------
    --< INSTALL_IN_SCHEMA >
    ---------------------------------------------------------------------
    -- Purpose: Install a REST service in a workspace schema.
    -- Parameters:
    --   P_CODE   PL/SQL installation block.
    --   P_SCHEMA Target workspace schema.
    procedure install_in_schema (
        p_code   in clob,
        p_schema in varchar2
    );

    ---------------------------------------------------------------------
    --< INSTALL_DEMO_TABLES >
    ---------------------------------------------------------------------
    -- Purpose: Install the EMP and DEPT demonstration objects and data.
    -- Parameters:
    --   P_SCHEMA Current parsing schema; defaults to the current schema.
    procedure install_demo_tables (
        p_schema in varchar2 default null
    );

    ---------------------------------------------------------------------
    --< INSTALL_DEMO_REST_SERVICE >
    ---------------------------------------------------------------------
    -- Purpose: Install the sample ORDS HR module and demonstration data.
    -- Parameters:
    --   P_SCHEMA Current parsing schema; defaults to the current schema.
    procedure install_demo_rest_service (
        p_schema in varchar2 default null
    );

    ---------------------------------------------------------------------
    --< REMOVE_DEMO_TABLES >
    ---------------------------------------------------------------------
    -- Purpose: Remove the EMP and DEPT demonstration objects.
    -- Parameters:
    --   P_SCHEMA Current parsing schema; defaults to the current schema.
    procedure remove_demo_tables (
        p_schema in varchar2 default null
    );

end rws_rest_ws;
/
