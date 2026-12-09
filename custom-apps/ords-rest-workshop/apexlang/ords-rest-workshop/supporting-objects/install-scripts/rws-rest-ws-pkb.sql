  CREATE OR REPLACE EDITIONABLE PACKAGE BODY "RWS_REST_WS" as
--------------------------------------------------------------------------------
-- RWS_REST_WS package body
-- Purpose: Implement REST Workshop request processing and ORDS operations.
--------------------------------------------------------------------------------
-- DBLINTER RULES
--
-- @dbLinter ignore(G-3130) Using Oracle join syntax because I'm old and set in my ways.
-- @dbLinter ignore(G-2340) Not Byte or Char semantics because we don't know the target databasse character set.
-- @dbLinter ignore(G-7210) We'll use as many lines in our packages as we like, thank you very much.
-- @dbLinter ignore(G-2330) Anywhere we're using a zero length string, we mean to do so.
-- @dbLinter ignore(G-4320) Loop labels omitted for readability.
-- @dbLinter ignore(G-4380) Loop Exit lables omitted for readability.
-- @dbLinter ignore(G-2410) We're passing back Text TRUE and FALSE because we're may be using these function in SQL.
-- @dbLinter ignore(G-5020) Not all ORA-NNNNN errors have built in exceptions. 
-- @dbLinter ignore(G-6010) Having a variable for every SQL we want to use with EXECUTE immedate is not practical
-- @dbLinter ignore(G-7130) Variable scope is a thing for a reason. Look it up!
-- @dbLinter ignore(G-2160) Very valid to initialize a variable on declaration.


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
    -- Private state
    -----------------------------------------------------------------------
    -- Purpose: Hold request state while building ORDS definitions from APEX
    -- collections during REST Workshop processing.

    G_HANDLER_SOURCE   CLOB;
    G_SOURCE_TYPE      VARCHAR2(4000);
    G_ROLE_IDS         SYS.OWA.VC_ARR;
    G_MODULE_IDS       SYS.OWA.VC_ARR;
    C_PACKAGE_OWNER CONSTANT VARCHAR2(128) := $$PLSQL_UNIT_OWNER;
    C_PACKAGE_OBJECT_NAME CONSTANT VARCHAR2(30) := 'RWS_REST_WS';
    C_PUBLIC_SYNONYM_NAME CONSTANT VARCHAR2(30) := 'RWS_REST_WS';
    C_ERR_PACKAGE_OWNER_REQUIRED CONSTANT PLS_INTEGER := -20852;
    C_ERR_PUBLIC_SYNONYM_CONFLICT CONSTANT PLS_INTEGER := -20853;
    C_ERR_CREATE_SYNONYM_PRIVILEGE CONSTANT PLS_INTEGER := -20854;
    C_ERR_DROP_SYNONYM_PRIVILEGE CONSTANT PLS_INTEGER := -20855;

    -----------------------------------------------------------------------
    -- Private methods
    -----------------------------------------------------------------------

    ---------------------------------------------------------------------

    ---------------------------------------------------------------------
    --< ASSERT_PACKAGE_OWNER >
    ---------------------------------------------------------------------
    -- Purpose: Require the invoker to own this package.
    -----------------------------------------------------------------------

PROCEDURE ASSERT_PACKAGE_OWNER IS
BEGIN
    IF SYS_CONTEXT('USERENV', 'CURRENT_USER') != C_PACKAGE_OWNER THEN
        RAISE_APPLICATION_ERROR(
            C_ERR_PACKAGE_OWNER_REQUIRED,
            APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.PACKAGE_OWNER_REQUIRED')
        );
    END IF;
END ASSERT_PACKAGE_OWNER;

FUNCTION SESSION_HAS_PRIVILEGE(P_PRIVILEGE IN VARCHAR2) RETURN BOOLEAN IS
    L_HAS_PRIVILEGE PLS_INTEGER;
BEGIN
    SELECT CASE
               WHEN EXISTS (
                   SELECT 1
                     FROM SESSION_PRIVS
                    WHERE PRIVILEGE = UPPER(P_PRIVILEGE)
               )
               THEN 1
               ELSE 0
           END
      INTO L_HAS_PRIVILEGE
      FROM SYS.DUAL;

    RETURN L_HAS_PRIVILEGE = 1;
END SESSION_HAS_PRIVILEGE;

    ---------------------------------------------------------------------
    --< CREATE_PUBLIC_SYNONYM >
    ---------------------------------------------------------------------
    -- Purpose: Create the public synonym only when its name is unoccupied.
    -----------------------------------------------------------------------
PROCEDURE CREATE_PUBLIC_SYNONYM IS
    L_OWNER       VARCHAR2(128);
    L_TABLE_NAME  ALL_SYNONYMS.TABLE_NAME%TYPE;
    L_TABLE_OWNER ALL_SYNONYMS.TABLE_OWNER%TYPE;
    L_SQL         VARCHAR2(4000);
BEGIN
    ASSERT_PACKAGE_OWNER;
    L_OWNER := C_PACKAGE_OWNER;

    SELECT MAX(TABLE_NAME),
           MAX(TABLE_OWNER)
      INTO L_TABLE_NAME,
           L_TABLE_OWNER
      FROM ALL_SYNONYMS
     WHERE OWNER = 'PUBLIC'
       AND SYNONYM_NAME = C_PUBLIC_SYNONYM_NAME;

    IF L_TABLE_NAME IS NULL THEN
        IF NOT SESSION_HAS_PRIVILEGE('CREATE PUBLIC SYNONYM') THEN
            RAISE_APPLICATION_ERROR(
                C_ERR_CREATE_SYNONYM_PRIVILEGE,
                APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.CREATE_PUBLIC_SYNONYM_PRIVILEGE_REQUIRED')
            );
        END IF;

        L_SQL :=
            'create public synonym ' || C_PUBLIC_SYNONYM_NAME || ' for ' ||
            SYS.DBMS_ASSERT.ENQUOTE_NAME(L_OWNER, CAPITALIZE => TRUE) ||
            '.' || C_PACKAGE_OBJECT_NAME;
        EXECUTE IMMEDIATE L_SQL;
    ELSIF L_TABLE_NAME = C_PACKAGE_OBJECT_NAME
          AND L_TABLE_OWNER = L_OWNER
    THEN
        NULL;
    ELSE
        RAISE_APPLICATION_ERROR(
            C_ERR_PUBLIC_SYNONYM_CONFLICT,
            APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.PUBLIC_SYNONYM_CONFLICT')
        );
    END IF;
END CREATE_PUBLIC_SYNONYM;

    ---------------------------------------------------------------------
    --< DROP_PUBLIC_SYNONYM >
    ---------------------------------------------------------------------
    -- Purpose: Drop the public synonym only when it points to this package.
    -----------------------------------------------------------------------
PROCEDURE DROP_PUBLIC_SYNONYM IS
    L_OWNER       VARCHAR2(128);
    L_TABLE_NAME  ALL_SYNONYMS.TABLE_NAME%TYPE;
    L_TABLE_OWNER ALL_SYNONYMS.TABLE_OWNER%TYPE;
    L_SQL         VARCHAR2(4000);
BEGIN
    ASSERT_PACKAGE_OWNER;
    L_OWNER := C_PACKAGE_OWNER;

    SELECT MAX(TABLE_NAME),
           MAX(TABLE_OWNER)
      INTO L_TABLE_NAME,
           L_TABLE_OWNER
      FROM ALL_SYNONYMS
     WHERE OWNER = 'PUBLIC'
       AND SYNONYM_NAME = C_PUBLIC_SYNONYM_NAME;

    IF L_TABLE_NAME IS NOT NULL THEN
        IF L_TABLE_NAME = C_PACKAGE_OBJECT_NAME
           AND L_TABLE_OWNER = L_OWNER
        THEN
            IF NOT SESSION_HAS_PRIVILEGE('DROP PUBLIC SYNONYM') THEN
                RAISE_APPLICATION_ERROR(
                    C_ERR_DROP_SYNONYM_PRIVILEGE,
                    APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.DROP_PUBLIC_SYNONYM_PRIVILEGE_REQUIRED')
                );
            END IF;

            L_SQL := 'drop public synonym ' || C_PUBLIC_SYNONYM_NAME;
            EXECUTE IMMEDIATE L_SQL;
        ELSE
            RAISE_APPLICATION_ERROR(
                C_ERR_PUBLIC_SYNONYM_CONFLICT,
                APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.PUBLIC_SYNONYM_CONFLICT')
            );
        END IF;
    END IF;
END DROP_PUBLIC_SYNONYM;

    ---------------------------------------------------------------------
    --< QUOTE_LITERAL >
    ---------------------------------------------------------------------
    -- Purpose: Quote a VARCHAR2 literal using the former APEX pre-escaping behavior.
    -----------------------------------------------------------------------
FUNCTION QUOTE_LITERAL(P_VALUE IN VARCHAR2) RETURN VARCHAR2 IS
BEGIN
    RETURN SYS.DBMS_ASSERT.ENQUOTE_LITERAL(
               REPLACE(P_VALUE, '''', ''''''));
END QUOTE_LITERAL;


---------------------------------------------------------------------
--< ASSERT_CURRENT_SCHEMA >
---------------------------------------------------------------------
-- Purpose: Require the requested schema to match the current parsing schema.
-----------------------------------------------------------------------
PROCEDURE ASSERT_CURRENT_SCHEMA(P_SCHEMA IN VARCHAR2) IS
BEGIN
    IF UPPER(P_SCHEMA) <> UPPER(SYS_CONTEXT('USERENV', 'CURRENT_SCHEMA')) THEN
        RAISE_APPLICATION_ERROR(-20850,
            APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.SCHEMA_MUST_BE_PARSING_SCHEMA'));
    END IF;
END ASSERT_CURRENT_SCHEMA;

---------------------------------------------------------------------
--< STRING_TO_TABLE >
---------------------------------------------------------------------
-- Purpose: Split a delimited string into an OWA string array. A leading or
-- trailing separator is ignored; on error, return the values collected.
-- Parameters: P_STR is the source string; P_SEP is the separator (default ':').
-- Returns: The delimited values in an OWA string array.
    FUNCTION STRING_TO_TABLE (
        P_STR   IN    VARCHAR2,
        P_SEP   IN    VARCHAR2 DEFAULT ':'
    ) RETURN SYS.OWA.VC_ARR IS

        L_TEMP           SYS.OWA.VC_ARR;
        L_STR          VARCHAR2(32000) := P_STR;
        L_POSITION            PLS_INTEGER;
        L_I              PLS_INTEGER := 1;
        L_SEP_LENGTH   PLS_INTEGER := LENGTH(P_SEP);
    BEGIN
        IF APEX_APPLICATION.G_DEBUG THEN
            APEX_DEBUG.ENTER('string_to_table', 'str', P_STR, 'sep', P_SEP);
        END IF;

        IF P_STR IS NULL OR P_SEP IS NULL THEN
            RETURN L_TEMP;
        END IF;

        -- Normalize a single separator at either edge before splitting;
        -- separators inside the value still delimit empty array elements.
        IF SUBSTR(L_STR, 1, L_SEP_LENGTH) = P_SEP THEN
            L_STR   := SUBSTR(L_STR, L_SEP_LENGTH + 1);
        END IF;

        IF SUBSTR(L_STR, LENGTH(L_STR) - L_SEP_LENGTH + 1) = P_SEP THEN
            L_STR   := SUBSTR(L_STR, 1, LENGTH(L_STR) - L_SEP_LENGTH);
        END IF;

        LOOP
            L_POSITION       := INSTR(L_STR, P_SEP);
            EXIT WHEN NVL(L_POSITION, 0) = 0;
            L_TEMP(L_I)   := SUBSTR(L_STR, 1, L_POSITION - 1);
            L_STR     := SUBSTR(L_STR, L_POSITION + L_SEP_LENGTH);
            L_I         := L_I + 1;
        END LOOP;

        L_TEMP(L_I)   := L_STR;
        RETURN L_TEMP;
    EXCEPTION
        WHEN OTHERS THEN
            RETURN L_TEMP;
    END STRING_TO_TABLE;

---------------------------------------------------------------------
--< BUILD_PARAMETER_CODE >
---------------------------------------------------------------------
-- Purpose: Generate the ORDS.DEFINE_PARAMETER call for parameters in a
-- collection row. P_MODULE_NAME, P_URI_TEMPLATE, P_METHOD, and
-- P_SEQ_ID identify the module, route, handler method, and parameter set.
-- Returns: Generated ORDS PL/SQL as a CLOB.

    FUNCTION BUILD_PARAMETER_CODE (
        P_MODULE_NAME    IN               VARCHAR2,
        P_URI_TEMPLATE   IN               VARCHAR2,
        P_METHOD         IN               VARCHAR2,
        P_SEQ_ID         IN               NUMBER
    ) RETURN CLOB IS
        L_CODE   CLOB;
    BEGIN
        IF APEX_APPLICATION.G_DEBUG THEN
            APEX_DEBUG.ENTER('build_parameter_code', 'p_module_name', P_MODULE_NAME, 'p_uri_template', P_URI_TEMPLATE, 'p_method'
            , P_METHOD, 'p_seq_id', P_SEQ_ID);
        END IF;

        IF P_SEQ_ID IS NOT NULL THEN
            -- Collection rows hold the parameter fields in C001-C006;
            -- quote each value as a PL/SQL literal before generating code.
            FOR R_PAR IN (
                SELECT N001   ID,
                       C001   NAME,
                       C002   BIND_VARIABLE_NAME,
                       C003   SOURCE_TYPE,
                       C004   ACCESS_METHOD,
                       C005   PARAM_TYPE,
                       C006   COMMENTS
                  FROM APEX_COLLECTIONS
                 WHERE COLLECTION_NAME   = 'ORDS_PARAMETERS'
                   AND SEQ_ID            = P_SEQ_ID
            ) LOOP
                L_CODE   := L_CODE ||
                '
                ORDS.DEFINE_PARAMETER(p_module_name         => ' ||
                QUOTE_LITERAL(P_MODULE_NAME) ||
                ',
                                       p_pattern            => ' ||
                QUOTE_LITERAL(P_URI_TEMPLATE) ||
                ',
                                       p_method             => ' ||
                QUOTE_LITERAL(P_METHOD) ||
                ',
                                       p_name               => ' ||
                QUOTE_LITERAL(R_PAR.NAME) ||
                ',
                                       p_bind_variable_name => ' ||
                QUOTE_LITERAL(R_PAR.BIND_VARIABLE_NAME) ||
                ',
                                       p_source_type        => ' ||
                QUOTE_LITERAL(R_PAR.SOURCE_TYPE) ||
                ',
                                       p_param_type         => ' ||
                QUOTE_LITERAL(R_PAR.PARAM_TYPE) ||
                ',
                                       p_access_method      => ' ||
                QUOTE_LITERAL(R_PAR.ACCESS_METHOD) ||
                ',
                                       p_comments           => ' ||
                QUOTE_LITERAL(R_PAR.COMMENTS) ||
                ');
            ';
            END LOOP;

            RETURN L_CODE;
        ELSE
            RAISE_APPLICATION_ERROR(-20850, APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.SEQ_ID'));
        END IF;

    END BUILD_PARAMETER_CODE;

---------------------------------------------------------------------
--< BUILD_HANDLER_CODE >
---------------------------------------------------------------------
-- Purpose: Generate ORDS handler and parameter definitions from the selected
-- handler collection row. The arguments identify its module, route, and
-- handler collection ID.
-- Returns: Generated ORDS PL/SQL as a CLOB.
    FUNCTION BUILD_HANDLER_CODE (
        P_MODULE_NAME    IN               VARCHAR2,
        P_URI_TEMPLATE   IN               VARCHAR2,
        P_HANDLER_ID     IN               NUMBER
    ) RETURN CLOB IS
        L_CODE   CLOB;
    BEGIN
        IF APEX_APPLICATION.G_DEBUG THEN
            APEX_DEBUG.ENTER('build_handler_code', 'p_module_name', P_MODULE_NAME, 'p_uri_template', P_URI_TEMPLATE, 'p_handler_id'
            , P_HANDLER_ID);
        END IF;

        IF P_HANDLER_ID IS NOT NULL THEN
            -- A handler is stored separately from its parameter rows.
            -- Emit the handler first, then its associated parameters.
            FOR R_H IN (
                SELECT N001      ID,
                       C001      SOURCE_TYPE,
                       C002      METHOD,
                       C003      MIMES_ALLOWED,
                       N003      ITEMS_PER_PAGE,
                       C004      COMMENTS,
                       CLOB001   SOURCE
                  FROM APEX_COLLECTIONS
                 WHERE COLLECTION_NAME   = 'ORDS_HANDLERS'
                   AND N001              = P_HANDLER_ID
            ) LOOP
                L_CODE   := L_CODE ||
                '
                ORDS.DEFINE_HANDLER(p_module_name     => ' ||
                QUOTE_LITERAL(P_MODULE_NAME) ||
                ',
                                     p_pattern        => ' ||
                QUOTE_LITERAL(P_URI_TEMPLATE) ||
                ',
                                     p_method         => ' ||
                QUOTE_LITERAL(R_H.METHOD) ||
                ',
                                     p_source_type    => ' ||
                QUOTE_LITERAL(R_H.SOURCE_TYPE) ||
                ',
                                     p_source         => ' ||
                QUOTE_LITERAL(R_H.SOURCE) ||
                ',' ||
                    CASE
                        -- ORDS defaults this argument when pagination is
                        -- not configured, so omit it rather than emit NULL.
                        WHEN R_H.ITEMS_PER_PAGE IS NOT NULL THEN '
                                     p_items_per_page => ' ||
                        QUOTE_LITERAL(R_H.ITEMS_PER_PAGE) ||
                        ','
                    END
                          ||
                '
                                     p_mimes_allowed  => ' ||
                QUOTE_LITERAL(REPLACE(R_H.MIMES_ALLOWED, CHR(32), '')) ||
                ',
                                     p_comments       => ' ||
                QUOTE_LITERAL(R_H.COMMENTS) ||
                ');
               ';

                FOR R_P IN (
                    SELECT SEQ_ID
                      FROM APEX_COLLECTIONS
                     WHERE COLLECTION_NAME   = 'ORDS_PARAMETERS'
                       AND N002              = R_H.ID
                ) LOOP
                    L_CODE   := L_CODE ||
                    BUILD_PARAMETER_CODE(P_MODULE_NAME => P_MODULE_NAME, P_URI_TEMPLATE => P_URI_TEMPLATE, P_METHOD => R_H.METHOD, P_SEQ_ID
                    => R_P.SEQ_ID);
                END LOOP;

            END LOOP;

            RETURN L_CODE;
        ELSE 
            RAISE_APPLICATION_ERROR(-20850, APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.HANDLER_ID'));
        END IF;

    END BUILD_HANDLER_CODE;

---------------------------------------------------------------------
--< BUILD_TEMPLATE_CODE >
---------------------------------------------------------------------
-- Purpose: Generate a template definition and its handlers from the selected
-- template collection row. P_MODULE_NAME names the module and
-- P_TEMPLATE_ID identifies the template.
-- Returns: Generated ORDS PL/SQL as a CLOB.
    FUNCTION BUILD_TEMPLATE_CODE (
        P_MODULE_NAME   IN              VARCHAR2,
        P_TEMPLATE_ID   IN              NUMBER
    ) RETURN CLOB IS
        L_CODE   CLOB;
    BEGIN
        IF APEX_APPLICATION.G_DEBUG THEN
            APEX_DEBUG.ENTER('build_template_code', 'p_module_name', P_MODULE_NAME, 'p_template_id', P_TEMPLATE_ID);
        END IF;

        IF P_TEMPLATE_ID IS NOT NULL THEN
            -- Templates own handlers; preserve this parent-to-child order
            -- in the generated ORDS installation block.
            FOR R_T IN (
                SELECT N001   ID,
                       C001   URI_TEMPLATE,
                       N003   PRIORITY,
                       C002   ETAG_TYPE,
                       C003   ETAG_QUERY,
                       C004   COMMENTS
                  FROM APEX_COLLECTIONS
                 WHERE COLLECTION_NAME   = 'ORDS_TEMPLATES'
                   AND N001              = P_TEMPLATE_ID
            ) LOOP
                L_CODE   := L_CODE ||
                '
            ORDS.DEFINE_TEMPLATE(p_module_name    => ' ||
                QUOTE_LITERAL(P_MODULE_NAME) ||
                ',
                                 p_pattern        => ' ||
                QUOTE_LITERAL(R_T.URI_TEMPLATE) ||
                ',
                                 p_priority       => ' ||
                R_T.PRIORITY ||
                ',
                                 p_etag_type      => ' ||
                QUOTE_LITERAL(R_T.ETAG_TYPE) ||
                ',
                                 p_etag_query     => ' ||
                QUOTE_LITERAL(R_T.ETAG_QUERY) ||
                ',
                                 p_comments       => ' ||
                QUOTE_LITERAL(R_T.COMMENTS) ||
                ');
            ';

                FOR R_H IN (
                    SELECT N001   ID
                      FROM APEX_COLLECTIONS
                     WHERE COLLECTION_NAME   = 'ORDS_HANDLERS'
                       AND N002              = R_T.ID
                ) LOOP
                    L_CODE   := L_CODE ||
                    BUILD_HANDLER_CODE(P_MODULE_NAME => P_MODULE_NAME, P_URI_TEMPLATE => R_T.URI_TEMPLATE, P_HANDLER_ID => R_H.ID);
                END LOOP;

            END LOOP;

            RETURN L_CODE;
        ELSE 
            RAISE_APPLICATION_ERROR(-20850, APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.TEMPLATE_ID'));
        END IF;

    END BUILD_TEMPLATE_CODE;

---------------------------------------------------------------------
--< BUILD_MODULE_CODE >
---------------------------------------------------------------------
-- Purpose: Generate a module definition and all of its templates and handlers.
-- Parameters: P_MODULE_ID identifies the module collection row.
-- Returns: Generated ORDS PL/SQL as a CLOB.
    FUNCTION BUILD_MODULE_CODE (
        P_MODULE_ID IN   NUMBER
    ) RETURN CLOB IS
        L_CODE   CLOB;
    BEGIN
        IF APEX_APPLICATION.G_DEBUG THEN
            APEX_DEBUG.ENTER('build_module_code', 'p_module_id', P_MODULE_ID);
        END IF;

        IF P_MODULE_ID IS NOT NULL THEN
            -- The module row supplies the base definition; child templates
            -- are appended after it so their handlers can be defined.
            FOR R_M IN (
                SELECT N001   ID,
                       C001   NAME,
                       C002   URI_PREFIX,
                       N002   ITEMS_PER_PAGE,
                       C003   STATUS,
                       C004   COMMENTS,
                       C006   ORIGINS_ALLOWED
                  FROM APEX_COLLECTIONS
                 WHERE COLLECTION_NAME   = 'ORDS_MODULES'
                   AND N001              = P_MODULE_ID
            ) LOOP

                L_CODE   := L_CODE ||
                '
              ORDS.DEFINE_MODULE(p_module_name    => ' ||
                QUOTE_LITERAL(R_M.NAME) ||
                ',
                                 p_base_path      => ' ||
                QUOTE_LITERAL(R_M.URI_PREFIX) ||
                ',
                                 p_items_per_page => ' ||
                R_M.ITEMS_PER_PAGE ||
                ',
                                 p_status         => ' ||
                QUOTE_LITERAL(R_M.STATUS) ||
                ',
                                 p_comments       => ' ||
                QUOTE_LITERAL(R_M.COMMENTS) ||
                ');
              ';

                IF R_M.ORIGINS_ALLOWED IS NOT NULL THEN
                    -- ORDS exposes allowed origins through a separate call.
                    L_CODE   := L_CODE ||
                    '
                 ORDS.SET_MODULE_ORIGINS_ALLOWED( p_module_name     => ' ||
                    QUOTE_LITERAL(R_M.NAME) ||
                    ',
                                                  p_origins_allowed => ' ||
                    QUOTE_LITERAL(R_M.ORIGINS_ALLOWED) ||
                    ');
                 ';

                END IF;

                FOR R_T IN (
                    SELECT N001   ID
                      FROM APEX_COLLECTIONS
                     WHERE COLLECTION_NAME   = 'ORDS_TEMPLATES'
                       AND N002              = R_M.ID
                ) LOOP
                    L_CODE   := L_CODE ||
                    BUILD_TEMPLATE_CODE(P_MODULE_NAME => R_M.NAME, P_TEMPLATE_ID => R_T.ID);
                END LOOP;

            END LOOP;

            RETURN L_CODE;
        ELSE 
            RAISE_APPLICATION_ERROR(-20850, APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.MODULE_ID'));
        END IF;

    END BUILD_MODULE_CODE;

---------------------------------------------------------------------
--< RUN_PLSQL_IN_CURRENT_SCHEMA >
---------------------------------------------------------------------
-- Purpose: Execute a PL/SQL block in the current application parsing schema.
-- Parameters: P_CODE contains the block; P_PARSE_AS must match the current schema.
-- Returns: 'SUCCESS'; execution errors are raised to the caller.
    FUNCTION RUN_PLSQL_IN_CURRENT_SCHEMA (
        P_CODE       IN CLOB,
        P_PARSE_AS   IN VARCHAR2
    ) RETURN VARCHAR2 IS
        L_CURSOR INTEGER := SYS.DBMS_SQL.OPEN_CURSOR;
        L_STMT   SYS.DBMS_SQL.VARCHAR2A;
        L_RESULT INTEGER;
        L_OFFSET PLS_INTEGER := 1;
        L_INDEX  PLS_INTEGER := 1;
    BEGIN
        ASSERT_CURRENT_SCHEMA(P_PARSE_AS);
        IF APEX_APPLICATION.G_DEBUG THEN
            APEX_DEBUG.ENTER('run_plsql_in_current_schema', 'p_parse_as', P_PARSE_AS);
            APEX_DEBUG.INFO('...Execute statement: %s', SUBSTR(P_CODE, 1, 32000), P_MAX_LENGTH => 32000);
        END IF;

        L_STMT(L_INDEX) := 'BEGIN' || CHR(10);
        L_INDEX := L_INDEX + 1;
        WHILE APEX_STRING.NEXT_CHUNK(
                  P_STR => P_CODE,
                  P_CHUNK => L_STMT(L_INDEX),
                  P_OFFSET => L_OFFSET) LOOP
            L_INDEX := L_INDEX + 1;
        END LOOP;
        L_STMT(L_INDEX) := CHR(10) || 'END;';

        SYS.DBMS_SQL.PARSE(
            C             => L_CURSOR,
            STATEMENT     => L_STMT,
            LB            => 1,
            UB            => L_INDEX,
            LFFLG         => FALSE,
            LANGUAGE_FLAG => SYS.DBMS_SQL.NATIVE);
        L_RESULT := SYS.DBMS_SQL.EXECUTE(L_CURSOR);
        SYS.DBMS_SQL.CLOSE_CURSOR(L_CURSOR);
        RETURN 'SUCCESS';
    EXCEPTION
        WHEN OTHERS THEN
            APEX_DEBUG.ERROR(SQLERRM || CHR(10) || SYS.DBMS_UTILITY.FORMAT_ERROR_BACKTRACE);
            IF SYS.DBMS_SQL.IS_OPEN(L_CURSOR) THEN
                SYS.DBMS_SQL.CLOSE_CURSOR(L_CURSOR);
            END IF;
            RAISE;
    END RUN_PLSQL_IN_CURRENT_SCHEMA;

-----------------------------------------------------------------------
-- Public methods
-----------------------------------------------------------------------

---------------------------------------------------------------------
--< PROCESS_REST_WS_REQUEST >
---------------------------------------------------------------------
-- Purpose: Handle a REST Workshop request and execute ORDS PL/SQL in the
-- application parsing schema. P_PARSE_AS must identify that same schema.
    PROCEDURE PROCESS_REST_WS_REQUEST (
        P_REQUEST    IN           VARCHAR2,
        P_PARSE_AS   IN           VARCHAR2
    ) IS
        L_CODE     CLOB;
        L_RESULT   VARCHAR2(32767);
    BEGIN
        IF APEX_APPLICATION.G_DEBUG THEN
            APEX_DEBUG.ENTER('process_rest_ws_request', 'p_request', P_REQUEST, 'p_parse_as', P_PARSE_AS);
        END IF;

        IF APEX_APPLICATION.G_DEBUG THEN
            APEX_DEBUG.INFO('...Create Module');
        END IF;

        -- Each request branch translates page-item state into ORDS calls.
        -- Create/update branches also maintain the session collections used
        -- to rebuild parent definitions after edits.
        case p_request
           when 'CREATE_MODULE' then
              L_CODE                             := '
                   ORDS.DEFINE_MODULE(
                       p_module_name     => ' ||
               QUOTE_LITERAL(V('P120_MODULE_NAME')) ||
               ',
                       p_base_path       => ' ||
               QUOTE_LITERAL(V('P120_URI_PREFIX')) ||
               ',
                       p_items_per_page  => ' ||
               QUOTE_LITERAL(V('P120_PAGINATION_SIZE')) ||
               ',
                       p_status          => ' ||
               QUOTE_LITERAL(V('P120_STATUS')) ||
               ',
                       p_comments        => ' ||
               QUOTE_LITERAL(V('P120_COMMENTS')) ||
               ');

                   -- Assign the Origins Allowed
                   ORDS.SET_MODULE_ORIGINS_ALLOWED(
                       p_module_name     => '
               ||
               QUOTE_LITERAL(V('P120_MODULE_NAME')) ||
               ',
                       p_origins_allowed => ' ||
               QUOTE_LITERAL(REPLACE(V('P120_ORIGINS_ALLOWED'), CHR(32), '')) ||
               ');
                   ';

               APEX_APPLICATION.G_PRINT_SUCCESS_MESSAGE   := APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.MODULE_CREATED');
           when 'UPDATE_MODULE' then
              IF APEX_APPLICATION.G_DEBUG THEN
                   APEX_DEBUG.INFO('...Update Module');
               END IF;

               L_CODE                             := null;

               -- Rename in ORDS before replacing its definition. The updated
               -- collection row is then the source for the full module rebuild.
               FOR R_M IN (
                   SELECT *
                     FROM APEX_COLLECTIONS
                    WHERE COLLECTION_NAME   = 'ORDS_MODULES'
                      AND N001              = V('P120_MODULE_ID')
               ) LOOP

                   IF R_M.C001 != V('P120_MODULE_NAME') THEN

                       L_CODE   := L_CODE ||
                       '
               ORDS.RENAME_MODULE(p_module_name => ' ||
                       QUOTE_LITERAL(R_M.C001) ||
                       ',
                                  p_new_name =>' ||
                       QUOTE_LITERAL(V('P120_MODULE_NAME')) ||
                       ');
               ';
                   END IF;

                   APEX_COLLECTION.UPDATE_MEMBER(P_COLLECTION_NAME => 'ORDS_MODULES', P_SEQ => R_M.SEQ_ID, P_N001 => V('P120_MODULE_ID'

                   ), P_C001 => V('P120_MODULE_NAME'), P_C002 => V('P120_URI_PREFIX'), P_N002 => NVL(V('P120_PAGINATION_SIZE'), 0),

                   P_C003 => V('P120_STATUS'), P_C004 => V('P120_COMMENTS'), 

                    P_C005 => R_M.C005, P_C006 => REPLACE(V('P120_ORIGINS_ALLOWED'), CHR(32), ''), P_N005 => R_M.N005);

                   L_CODE   := L_CODE ||
                   BUILD_MODULE_CODE(P_MODULE_ID => V('P120_MODULE_ID'));
               END LOOP;

               APEX_APPLICATION.G_PRINT_SUCCESS_MESSAGE   := APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.MODULE_UPDATED');
           when 'DELETE_MODULE' then
              IF APEX_APPLICATION.G_DEBUG THEN
                   APEX_DEBUG.INFO('...Delete Module');
               END IF;

               L_CODE                             := '
                   -- Delete the module
                   ORDS.DELETE_MODULE( p_module_name => ' ||
               QUOTE_LITERAL(V('P120_MODULE_NAME')) ||
               ');
                  ';

               APEX_APPLICATION.G_PRINT_SUCCESS_MESSAGE   := APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.MODULE_DELETED');
           when 'CREATE_TEMPLATE' then
              IF APEX_APPLICATION.G_DEBUG THEN
                   APEX_DEBUG.INFO('...Create Template');
               END IF;

               L_CODE                             := '
                   -- Create the module
                   ORDS.DEFINE_TEMPLATE(
                     p_module_name     => '
               ||
               QUOTE_LITERAL(V('P130_MODULE_NAME')) ||
               ',
                     p_pattern         => ' ||
               QUOTE_LITERAL(V('P130_URI_PATTERN')) ||
               ',
                     p_priority        => ' ||
               QUOTE_LITERAL(V('P130_PRIORITY')) ||
               ',
                     p_etag_type       => ' ||
               QUOTE_LITERAL(V('P130_ETAG_TYPE')) ||
               ',
                     p_etag_query      => ' ||
               QUOTE_LITERAL(V('P130_ETAG_QUERY')) ||
               ',
                     p_comments        => ' ||
               QUOTE_LITERAL(V('P130_COMMENTS')) ||
               ');
                  ';

               APEX_APPLICATION.G_PRINT_SUCCESS_MESSAGE   := APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.TEMPLATE_CREATED');
           when 'UPDATE_TEMPLATE' then
              IF APEX_APPLICATION.G_DEBUG THEN
                   APEX_DEBUG.INFO('...Update Template');
               END IF;

               L_CODE                             := null;

               -- Save edited values first so the code generator sees the new
               -- template fields and can rebuild it or its parent module.
               FOR R_T IN (
                   SELECT *
                     FROM APEX_COLLECTIONS
                    WHERE COLLECTION_NAME   = 'ORDS_TEMPLATES'
                      AND N001              = V('P130_TEMPLATE_ID')
               ) LOOP

                   IF R_T.C001 != V('P130_URI_PATTERN') THEN
                       -- A changed URI pattern needs the module rebuilt so the
                       -- template and dependent handlers use the new pattern.

                       L_CODE   := L_CODE ||
                       '
                --**** UNCOMMENT THIS WHEN RENAME IS WORKING
                -- ORDS.DELETE_TEMPLATE(p_tamplate_name => '
                       ||
                       QUOTE_LITERAL(R_T.C001) ||
                       ',
                --                     p_new_name      =>' ||
                       QUOTE_LITERAL(V('P130_URI_PATTERN')) ||
                       ');
                ';
                   END IF;

                   APEX_COLLECTION.UPDATE_MEMBER(P_COLLECTION_NAME => 'ORDS_TEMPLATES', P_SEQ => R_T.SEQ_ID, P_N001 => V('P130_TEMPLATE_ID'

                   ), P_N002 => R_T.N002, P_C001 => V('P130_URI_PATTERN'), P_N003 => V('P130_PRIORITY'), P_C002 => V('P130_ETAG_TYPE'

                   ), P_C003 => V('P130_ETAG_QUERY'), 

                    P_C004 => V('P130_COMMENTS'), 

                    P_N005 => R_T.N005);

                   IF R_T.C001 != V('P130_URI_PATTERN') THEN 
                       L_CODE   := L_CODE ||
                       BUILD_MODULE_CODE(P_MODULE_ID => V('P130_MODULE_ID'));
                   ELSE 
                       L_CODE   := L_CODE ||
                       BUILD_TEMPLATE_CODE(P_MODULE_NAME => V('P130_MODULE_NAME'), P_TEMPLATE_ID => V('P130_TEMPLATE_ID'));
                   END IF;

               END LOOP;

               APEX_APPLICATION.G_PRINT_SUCCESS_MESSAGE   := APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.TEMPLATE_UPDATED');
           when 'DELETE_TEMPLATE' then
              IF APEX_APPLICATION.G_DEBUG THEN
                   APEX_DEBUG.INFO('...Delete Template');
               END IF;

               L_CODE                             := null;

               -- Remove the selected template from Workshop state before
               -- regenerating the remaining module definitions.
               FOR R_T IN (
                   SELECT *
                     FROM APEX_COLLECTIONS
                    WHERE COLLECTION_NAME   = 'ORDS_TEMPLATES'
                      AND N001              = V('P130_TEMPLATE_ID')
               ) LOOP

                   APEX_COLLECTION.DELETE_MEMBER(P_COLLECTION_NAME => 'ORDS_TEMPLATES', P_SEQ => R_T.SEQ_ID);

               END LOOP;

               L_CODE                             := L_CODE ||
               BUILD_MODULE_CODE(P_MODULE_ID => V('P130_MODULE_ID'));

               APEX_APPLICATION.G_PRINT_SUCCESS_MESSAGE   := APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.TEMPLATE_DELETED');
           when 'CREATE_HANDLER' then
              IF APEX_APPLICATION.G_DEBUG THEN
                   APEX_DEBUG.INFO('...Create Handler');
               END IF;

               G_HANDLER_SOURCE := V('P140_SOURCE');

               -- GET handlers support ORDS query/resource representations;
               -- other HTTP methods execute PL/SQL blocks.
               IF V('P140_METHOD') = 'GET' THEN
                   G_SOURCE_TYPE   :=
                       CASE
                           WHEN V('P140_SOURCE_TYPE') = 'collection' THEN 'json/collection'
                           WHEN V('P140_SOURCE_TYPE') = 'item' THEN 'json/item'
                           WHEN V('P140_SOURCE_TYPE') = 'query' AND V('P140_FORMAT') = 'csv' THEN 'csv/query'
                           WHEN V('P140_SOURCE_TYPE') = 'query' AND V('P140_FORMAT') = 'json' THEN 'json/query'
                           WHEN V('P140_SOURCE_TYPE') = 'onerow' THEN 'json/query;type=single'
                           WHEN V('P140_SOURCE_TYPE') = 'feed' THEN 'json/query;type=feed'
                           WHEN V('P140_SOURCE_TYPE') = 'plsql' THEN 'plsql/block'
                           WHEN V('P140_SOURCE_TYPE') = 'media' THEN 'resource/lob'
                       END;
               ELSE 
                   G_SOURCE_TYPE   := 'plsql/block';
               END IF;

               L_CODE                             := '
             ORDS.DEFINE_HANDLER(
                p_module_name    => ' ||
               QUOTE_LITERAL(V('P140_MODULE_NAME')) ||
               ',
                p_pattern        => ' ||
               QUOTE_LITERAL(V('P140_URI_TEMPLATE')) ||
               ',
                p_method         => ' ||
               QUOTE_LITERAL(V('P140_METHOD')) ||
               ',
                p_source_type    => ' ||
               QUOTE_LITERAL(G_SOURCE_TYPE) ||
               ',' ||
                   CASE
                       WHEN V('P140_ITEMS_PER_PAGE') IS NOT NULL THEN '
                p_items_per_page =>  ' ||
                       QUOTE_LITERAL(V('P140_ITEMS_PER_PAGE')) ||
                       ','
                   END
                         ||
               '
                p_mimes_allowed  => ' ||
               QUOTE_LITERAL(REPLACE(V('P140_MIME_TYPES_ALLOWED'), CHR(32), '')) ||
               ',
                p_comments       => ' ||
               QUOTE_LITERAL(V('P140_COMMENTS')) ||
               ',
                p_source         => ' ||
               QUOTE_LITERAL(G_HANDLER_SOURCE) ||
               ');
            ';

               -- Only newly added parameters are emitted during creation;
               -- the page's changed-parameter collection tracks row status.
               FOR R_PAR IN (
                   SELECT N001   ID,
                          C001   NAME,
                          C002   BIND_VARIABLE_NAME,
                          C003   SOURCE_TYPE,
                          C004   ACCESS_METHOD,
                          C005   PARAM_TYPE,
                          C006   COMMENTS,
                          C007   ROW_STATUS
                     FROM APEX_COLLECTIONS
                    WHERE COLLECTION_NAME   = 'CHANGED_PARAMS'
               ) LOOP
                   IF R_PAR.ROW_STATUS = 'C' THEN  
                       L_CODE   := L_CODE ||
                       '
                    ORDS.DEFINE_PARAMETER(
                        p_module_name        => ' ||
                       QUOTE_LITERAL(V('P140_MODULE_NAME')) ||
                       ',
                        p_pattern            => ' ||
                       QUOTE_LITERAL(V('P140_URI_TEMPLATE')) ||
                       ',
                        p_method             => ' ||
                       QUOTE_LITERAL(V('P140_METHOD')) ||
                       ',
                        p_name               => ' ||
                       QUOTE_LITERAL(R_PAR.NAME) ||
                       ',
                        p_bind_variable_name => ' ||
                       QUOTE_LITERAL(R_PAR.BIND_VARIABLE_NAME) ||
                       ',
                        p_source_type        => ' ||
                       QUOTE_LITERAL(R_PAR.SOURCE_TYPE) ||
                       ',
                        p_param_type         => ' ||
                       QUOTE_LITERAL(R_PAR.PARAM_TYPE) ||
                       ',
                        p_access_method      => ' ||
                       QUOTE_LITERAL(R_PAR.ACCESS_METHOD) ||
                       ',
                        p_comments           => ' ||
                       QUOTE_LITERAL(R_PAR.COMMENTS) ||
                       ');
                ';

                   END IF;
               END LOOP;

               APEX_APPLICATION.G_PRINT_SUCCESS_MESSAGE   := APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.HANDLER_CREATED');
           when 'UPDATE_HANDLER' then
              IF APEX_APPLICATION.G_DEBUG THEN
                   APEX_DEBUG.INFO('...Update Handler');
               END IF;

               L_CODE                             := null;

               FOR R_H IN (
                   SELECT *
                     FROM APEX_COLLECTIONS
                    WHERE COLLECTION_NAME   = 'ORDS_HANDLERS'
                      AND N001              = V('P140_HANDLER_ID')
               ) LOOP

                   G_HANDLER_SOURCE := V('P140_SOURCE');

                   -- Map the Workshop source selection to the ORDS media type
                   -- before saving the handler's edited collection row.
                   IF V('P140_METHOD') = 'GET' THEN
                       G_SOURCE_TYPE   :=
                           CASE
                               WHEN V('P140_SOURCE_TYPE') = 'collection' THEN 'json/collection'
                               WHEN V('P140_SOURCE_TYPE') = 'item' THEN 'json/item'
                               WHEN V('P140_SOURCE_TYPE') = 'query' AND V('P140_FORMAT') = 'csv' THEN 'csv/query'
                               WHEN V('P140_SOURCE_TYPE') = 'query' AND V('P140_FORMAT') = 'json' THEN 'json/query'
                               WHEN V('P140_SOURCE_TYPE') = 'plsql' THEN 'plsql/block'
                               WHEN V('P140_SOURCE_TYPE') = 'onerow' THEN 'json/query;type=single'
                               WHEN V('P140_SOURCE_TYPE') = 'feed' THEN 'json/query;type=feed'
                               WHEN V('P140_SOURCE_TYPE') = 'media' THEN 'resource/lob'
                           END;

                   ELSE 
                       G_SOURCE_TYPE   := 'plsql/block';
                   END IF;

                   APEX_COLLECTION.UPDATE_MEMBER(P_COLLECTION_NAME => 'ORDS_HANDLERS', P_SEQ => R_H.SEQ_ID, P_N001 => V('P140_HANDLER_ID'

                   ), P_N002 => R_H.N002, P_C001 => G_SOURCE_TYPE, P_C002 => R_H.C002, 

                    P_C003 => REPLACE(V('P140_MIME_TYPES_ALLOWED'), CHR(32), ''), P_N003 => V('P140_ITEMS_PER_PAGE'), P_C004 => V('P140_COMMENTS'), P_CLOB001

                   => G_HANDLER_SOURCE);

                   -- Apply parameter edits to the backing collection first;
                   -- the subsequent generator emits the handler's current set.
                   FOR R_PAR IN (
                       SELECT N001   ID,
                              C001   NAME,
                              C002   BIND_VARIABLE_NAME,
                              C003   SOURCE_TYPE,
                              C004   ACCESS_METHOD,
                              C005   PARAM_TYPE,
                              C006   COMMENTS,
                              C007   ROW_STATUS
                         FROM APEX_COLLECTIONS
                        WHERE COLLECTION_NAME   = 'CHANGED_PARAMS'
                   ) LOOP
                       case r_par.row_status
                          when 'C' then
                             APEX_COLLECTION.ADD_MEMBER(P_COLLECTION_NAME => 'ORDS_PARAMETERS', P_N002 => V('P140_HANDLER_ID'), P_C001
                              => R_PAR.NAME, P_C002 => R_PAR.BIND_VARIABLE_NAME, P_C003 => R_PAR.SOURCE_TYPE, P_C004 => R_PAR.ACCESS_METHOD, P_C005
                              => R_PAR.PARAM_TYPE, P_C006 => R_PAR.COMMENTS);
                          when 'U' then
                             FOR R_P IN (
                                  SELECT *
                                    FROM APEX_COLLECTIONS
                                   WHERE COLLECTION_NAME   = 'ORDS_PARAMETERS'
                                     AND N001              = R_PAR.ID
                              ) LOOP
                                  APEX_COLLECTION.UPDATE_MEMBER(P_COLLECTION_NAME => 'ORDS_PARAMETERS', P_SEQ => R_P.SEQ_ID, P_N001 => R_P.N001, P_N002 => R_P.N002, P_C001 => R_PAR.NAME, P_C002 => R_PAR.BIND_VARIABLE_NAME, P_C003 => R_PAR.SOURCE_TYPE
                                  , P_C004 => R_PAR.ACCESS_METHOD, P_C005 => R_PAR.PARAM_TYPE, P_C006 => R_PAR.COMMENTS);
                              END LOOP;
                          when 'D' then
                             FOR R_P IN (
                                  SELECT SEQ_ID
                                    FROM APEX_COLLECTIONS
                                   WHERE COLLECTION_NAME   = 'ORDS_PARAMETERS'
                                     AND N001              = R_PAR.ID
                              ) LOOP
                                  APEX_COLLECTION.DELETE_MEMBER(P_COLLECTION_NAME => 'ORDS_PARAMETERS', P_SEQ => R_P.SEQ_ID);
                              END LOOP;
                       end case;
                   END LOOP;

                   L_CODE   := L_CODE ||
                   BUILD_HANDLER_CODE(P_MODULE_NAME => V('P140_MODULE_NAME'), P_URI_TEMPLATE => V('P140_URI_TEMPLATE'), P_HANDLER_ID
                   => V('P140_HANDLER_ID'));

               END LOOP;

               APEX_APPLICATION.G_PRINT_SUCCESS_MESSAGE   := APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.HANDLER_UPDATED');
           when 'DELETE_HANDLER' then
              IF APEX_APPLICATION.G_DEBUG THEN
                   APEX_DEBUG.INFO('...Delete Handler');
               END IF;

               L_CODE                             := null;

               -- Delete the handler row, then regenerate the containing
               -- template so ORDS receives its remaining handlers.
               FOR R_H IN (
                   SELECT SEQ_ID
                     FROM APEX_COLLECTIONS
                    WHERE COLLECTION_NAME   = 'ORDS_HANDLERS'
                      AND N001              = V('P140_HANDLER_ID')
               ) LOOP

                   APEX_COLLECTION.DELETE_MEMBER(P_COLLECTION_NAME => 'ORDS_HANDLERS', P_SEQ => R_H.SEQ_ID);

               END LOOP;

               L_CODE                             := L_CODE ||
               BUILD_TEMPLATE_CODE(P_MODULE_NAME => V('P140_MODULE_NAME'), P_TEMPLATE_ID => V('P140_TEMPLATE_ID'));

               APEX_APPLICATION.G_PRINT_SUCCESS_MESSAGE   := APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.HANDLER_DELETED');
           when 'CREATE_ROLE' then
              IF APEX_APPLICATION.G_DEBUG THEN
                   APEX_DEBUG.INFO('...Create Role');
               END IF;

               L_CODE                             := '
             ORDS.CREATE_ROLE(
                p_role_name => ' ||
               QUOTE_LITERAL(V('P180_ROLE_NAME')) ||
               ');
            ';

               APEX_APPLICATION.G_PRINT_SUCCESS_MESSAGE   := APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.ROLE_CREATED');
           when 'DELETE_ROLE' then
              IF APEX_APPLICATION.G_DEBUG THEN
                   APEX_DEBUG.INFO('...Delete Role');
               END IF;

               L_CODE                             := '
             ORDS.DELETE_ROLE(
                p_role_name => ' ||
               QUOTE_LITERAL(V('P180_ROLE_NAME')) ||
               ');
             ';

               APEX_APPLICATION.G_PRINT_SUCCESS_MESSAGE   := APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.ROLE_UPDATED');
           when 'UPDATE_ROLE' then
              IF APEX_APPLICATION.G_DEBUG THEN
                   APEX_DEBUG.INFO('...Update Role');
               END IF;

               -- ORDS role updates here are implemented as a rename from the
               -- stored name to the name submitted by the page.
               FOR R_ROW IN (
                   SELECT C001   NAME
                     FROM APEX_COLLECTIONS
                    WHERE COLLECTION_NAME   = 'ORDS_ROLES'
                      AND N001              = V('P180_ROLE_ID')
               ) LOOP
                   L_CODE   := '
                ORDS.RENAME_ROLE(p_role_name => ' ||
                   QUOTE_LITERAL(R_ROW.NAME) ||
                   ',
                                 p_new_name  => ' ||
                   QUOTE_LITERAL(V('P180_ROLE_NAME')) ||
                   ');
                ';
               END LOOP;

               APEX_APPLICATION.G_PRINT_SUCCESS_MESSAGE   := APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.ROLE_DELETED');
           when 'CREATE_PRIVILEGE' then
              IF APEX_APPLICATION.G_DEBUG THEN
                   APEX_DEBUG.INFO('...Create Privilege');
               END IF;

               L_CODE                             := '
    DECLARE
        l_roles              sys.owa.vc_arr;
        l_modules            sys.owa.vc_arr;
        l_patterns           sys.owa.vc_arr;
    BEGIN
    '
               ;

               -- Page items store selected IDs as colon-delimited strings.
               -- Resolve each ID to the ORDS role/module name expected by API.
               G_ROLE_IDS                         := STRING_TO_TABLE(V('P160_ROLES'));
               FOR L_ELEM IN 1..G_ROLE_IDS.COUNT LOOP
                   FOR R_ROW IN (
                       SELECT C001   ROLE_NAME
                         FROM APEX_COLLECTIONS
                        WHERE COLLECTION_NAME   = 'ORDS_ROLES'
                          AND N001              = G_ROLE_IDS(L_ELEM)
                   ) LOOP
                       L_CODE   := L_CODE ||
                       'l_roles(' ||
                       L_ELEM ||
                       ') := ' ||
                       QUOTE_LITERAL(R_ROW.ROLE_NAME) ||
                       ';
            ';
                   END LOOP;
               END LOOP;

               G_MODULE_IDS                       := STRING_TO_TABLE(V('P160_MODULES'));
               FOR L_ELEM IN 1..G_MODULE_IDS.COUNT LOOP
                   FOR R_ROW IN (
                       SELECT C001   MODULE_NAME
                         FROM APEX_COLLECTIONS
                        WHERE COLLECTION_NAME   = 'ORDS_MODULES'
                          AND N001              = G_MODULE_IDS(L_ELEM)
                   ) LOOP
                       L_CODE   := L_CODE ||
                       'l_modules(' ||
                       L_ELEM ||
                       ') := ' ||
                       QUOTE_LITERAL(R_ROW.MODULE_NAME) ||
                       ';
            ';
                   END LOOP;
               END LOOP;

               -- On creation, all changed pattern rows marked C are new
               -- privilege mappings and become entries in p_patterns.
               FOR R_PAT IN (
                   SELECT ROWNUM,
                          C001
                     FROM APEX_COLLECTIONS
                    WHERE COLLECTION_NAME   = 'CHANGED_PATTERNS'
                      AND C002              = 'C'
               ) LOOP
                   L_CODE   := L_CODE ||
                   'l_patterns(' ||
                   R_PAT.ROWNUM ||
                   ') := ' ||
                   QUOTE_LITERAL(R_PAT.C001) ||
                   ';
        ';
               END LOOP;

               L_CODE                             := L_CODE ||
               '
    ORDS.DEFINE_PRIVILEGE(
        p_privilege_name => ' ||
               QUOTE_LITERAL(V('P160_PRIVILEGE_NAME')) ||
               ',
        p_roles          => l_roles,
        p_patterns       => l_patterns,
        p_modules        => l_modules,
        p_label          => '
               ||
               QUOTE_LITERAL(V('P160_LABEL')) ||
               ',
        p_description    => ' ||
               QUOTE_LITERAL(V('P160_DESCRIPTION')) ||
               ',
        p_comments       => ' ||
               QUOTE_LITERAL(V('P160_COMMENTS')) ||
               ');

     end;';

               APEX_APPLICATION.G_PRINT_SUCCESS_MESSAGE   := APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.PRIVILEGE_CREATED');
           when 'UPDATE_PRIVILEGE' then
              IF APEX_APPLICATION.G_DEBUG THEN
                   APEX_DEBUG.INFO('...Update Privilege');
               END IF;

               L_CODE                             := '
    DECLARE
        l_roles              sys.owa.vc_arr;
        l_modules            sys.owa.vc_arr;
        l_patterns           sys.owa.vc_arr;
    BEGIN
    '
               ;

               -- Rebuild the roles/modules arrays from the current selections.
               -- Pattern rows are merged with unchanged stored mappings below.
               G_ROLE_IDS                         := STRING_TO_TABLE(V('P160_ROLES'));
               FOR L_ELEM IN 1..G_ROLE_IDS.COUNT LOOP
                   FOR R_ROW IN (
                       SELECT C001   ROLE_NAME
                         FROM APEX_COLLECTIONS
                        WHERE COLLECTION_NAME   = 'ORDS_ROLES'
                          AND N001              = G_ROLE_IDS(L_ELEM)
                   ) LOOP
                       L_CODE   := L_CODE ||
                       'l_roles(' ||
                       L_ELEM ||
                       ') := ' ||
                       QUOTE_LITERAL(R_ROW.ROLE_NAME) ||
                       ';
            ';
                   END LOOP;
               END LOOP;

               G_MODULE_IDS                       := STRING_TO_TABLE(V('P160_MODULES'));
               FOR L_ELEM IN 1..G_MODULE_IDS.COUNT LOOP
                   FOR R_ROW IN (
                       SELECT C001   MODULE_NAME
                         FROM APEX_COLLECTIONS
                        WHERE COLLECTION_NAME   = 'ORDS_MODULES'
                          AND N001              = G_MODULE_IDS(L_ELEM)
                   ) LOOP
                       L_CODE   := L_CODE ||
                       'l_modules(' ||
                       L_ELEM ||
                       ') := ' ||
                       QUOTE_LITERAL(R_ROW.MODULE_NAME) ||
                       ';
            ';
                   END LOOP;
               END LOOP;

               -- Include changed/new patterns and retain old mappings unless
               -- their GUID is marked updated or deleted in CHANGED_PATTERNS.
               FOR R_PAT IN (
                   SELECT ROWNUM,
                          PATTERN
                     FROM (
                       SELECT C001   PATTERN
                         FROM APEX_COLLECTIONS
                        WHERE COLLECTION_NAME   = 'CHANGED_PATTERNS'
                          AND C002 IN (
                           'U',
                           'C'
                       )  
                       UNION
                       ( SELECT C002   PATTERN
                         FROM APEX_COLLECTIONS
                        WHERE COLLECTION_NAME   = 'ORDS_PRIVILEGE_MAPPINGS'
                          AND N001              = V('P160_PRIVILEGE_ID')
                          AND C003 NOT IN (
                           SELECT C003   GUID  -- @dbLinter ignore(G-3120) Not needed for single tables
                             FROM APEX_COLLECTIONS
                            WHERE COLLECTION_NAME   = 'CHANGED_PATTERNS'
                              AND C002 IN (
                               'U',
                               'D'
                           )
                       )
                       )
                   )
               ) LOOP
                   L_CODE   := L_CODE ||
                   'l_patterns(' ||
                   R_PAT.ROWNUM ||
                   ') := ' ||
                   QUOTE_LITERAL(R_PAT.PATTERN) ||
                   ';
        ';
               END LOOP;

               -- ORDS privilege names cannot be renamed in place here; remove
               -- the old name before defining the privilege under its new name.
               FOR R_P IN (
                   SELECT C002   NAME
                     FROM APEX_COLLECTIONS
                    WHERE COLLECTION_NAME   = 'ORDS_PRIVILEGES'
                      AND N001              = V('P160_PRIVILEGE_ID')
               ) LOOP
                   IF R_P.NAME != V('P160_PRIVILEGE_NAME') THEN
                       L_CODE   := L_CODE ||
                       '
            ORDS.DELETE_PRIVILEGE(' ||
                       QUOTE_LITERAL(R_P.NAME) ||
                       ');
            ';

                   END IF;
               END LOOP;

               L_CODE                             := L_CODE ||
               '
    ORDS.DEFINE_PRIVILEGE(
        p_privilege_name => ' ||
               QUOTE_LITERAL(V('P160_PRIVILEGE_NAME')) ||
               ',
        p_roles          => l_roles,
        p_patterns       => l_patterns,
        p_modules        => l_modules,
        p_label          => '
               ||
               QUOTE_LITERAL(V('P160_LABEL')) ||
               ',
        p_description    => ' ||
               QUOTE_LITERAL(V('P160_DESCRIPTION')) ||
               ',
        p_comments       => ' ||
               QUOTE_LITERAL(V('P160_COMMENTS')) ||
               ');
     end;';

               APEX_APPLICATION.G_PRINT_SUCCESS_MESSAGE   := APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.PRIVILEGE_UPDATED');
           when 'DELETE_PRIVILEGE' then
              IF APEX_APPLICATION.G_DEBUG THEN
                   APEX_DEBUG.INFO('...Delete Privilege');
               END IF;

               L_CODE                             := '
            ORDS.DELETE_PRIVILEGE(p_name  => ' ||
               QUOTE_LITERAL(V('P160_PRIVILEGE_NAME')) ||
               ');
        ';

               APEX_APPLICATION.G_PRINT_SUCCESS_MESSAGE   := APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.PRIVILEGE_DELETED');
           else
              IF APEX_APPLICATION.G_DEBUG THEN
                   APEX_DEBUG.INFO('...No Action Taken');
               END IF;

               -- Unknown actions intentionally produce no dynamic statement.
               L_CODE   := NULL;
        end case;

        IF APEX_APPLICATION.G_DEBUG THEN
            APEX_DEBUG.INFO('...Executing Code');
        END IF;

        IF L_CODE IS NOT NULL THEN
            -- Execute only after collection changes and generated source
            -- are complete, using the selected parsing schema.
            L_RESULT   := RUN_PLSQL_IN_CURRENT_SCHEMA(P_CODE => L_CODE, P_PARSE_AS => P_PARSE_AS);
        END IF;

    END PROCESS_REST_WS_REQUEST;

---------------------------------------------------------------------
--< GET_SCHEMA_ALIAS >
---------------------------------------------------------------------
-- Purpose: Return the ORDS URL mapping pattern for P_SCHEMA, or an error marker
-- if the schema lookup cannot be completed.
    FUNCTION GET_SCHEMA_ALIAS (
        P_SCHEMA IN VARCHAR2
    ) RETURN VARCHAR2 IS
        L_PATTERN VARCHAR2(32767);
    BEGIN
        ASSERT_CURRENT_SCHEMA(P_SCHEMA);
        SELECT PATTERN
          INTO L_PATTERN
          FROM USER_ORDS_SCHEMAS
         WHERE PARSING_SCHEMA = UPPER(P_SCHEMA);
        RETURN L_PATTERN;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN NULL;
        WHEN OTHERS THEN RETURN SUBSTR('** ' ||SQLERRM || ' - Backtrace: ' || sys.dbms_utility.format_error_backtrace, 1, 32767);
    END GET_SCHEMA_ALIAS;

---------------------------------------------------------------------
--< SCHEMA_IS_ORDS_ENABLED >
---------------------------------------------------------------------
-- Purpose: Check whether ORDS is enabled for the current schema.
    FUNCTION SCHEMA_IS_ORDS_ENABLED (
        P_SCHEMA IN VARCHAR2
    ) RETURN VARCHAR2 IS
        L_SCHEMA_EXISTS VARCHAR2(5);
    BEGIN
        ASSERT_CURRENT_SCHEMA(P_SCHEMA);
        SELECT CASE WHEN EXISTS (
                   SELECT 1
                     FROM USER_ORDS_SCHEMAS
                    WHERE PARSING_SCHEMA = UPPER(P_SCHEMA)
               ) THEN 'TRUE' ELSE 'FALSE' END
          INTO L_SCHEMA_EXISTS
          FROM DUAL;
        RETURN L_SCHEMA_EXISTS;
    EXCEPTION
        WHEN OTHERS THEN RETURN SUBSTR('** ' ||SQLERRM || ' - Backtrace: ' || sys.dbms_utility.format_error_backtrace, 1, 32767);
    END SCHEMA_IS_ORDS_ENABLED;

---------------------------------------------------------------------
--< GET_ENABLED_OBJECT >
---------------------------------------------------------------------
-- Purpose: Return ORDS settings for an enabled object.
    FUNCTION GET_ENABLED_OBJECT (
        P_SCHEMA IN VARCHAR2,
        P_OBJECT IN VARCHAR2
    ) RETURN VARCHAR2 IS
        L_ENABLED_OBJECT VARCHAR2(32767);
    BEGIN
        ASSERT_CURRENT_SCHEMA(P_SCHEMA);
        SELECT OBJECT_ALIAS || ':' || STATUS || ':' || AUTO_REST_AUTH
          INTO L_ENABLED_OBJECT
          FROM USER_ORDS_OBJECTS
         WHERE PARSING_SCHEMA = UPPER(P_SCHEMA)
           AND PARSING_OBJECT = UPPER(P_OBJECT);
        RETURN L_ENABLED_OBJECT;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN '::';
        WHEN OTHERS THEN RETURN SUBSTR('** ' ||SQLERRM || ' - Backtrace: ' || sys.dbms_utility.format_error_backtrace, 1, 32767);
    END GET_ENABLED_OBJECT;

---------------------------------------------------------------------
--< ASSERT_BOOLEAN >
---------------------------------------------------------------------
-- Purpose: Normalize a textual boolean to lower case and reject values other
-- than TRUE, FALSE, or NULL.
FUNCTION ASSERT_BOOLEAN (
    P_STRING IN VARCHAR2 )
    RETURN VARCHAR2
IS
    L_VALUE VARCHAR2(5) := LOWER(P_STRING);
BEGIN
    IF L_VALUE = 'true' THEN
        RETURN 'true';
    ELSIF L_VALUE = 'false' THEN
        RETURN 'false';
    ELSIF L_VALUE IS NULL THEN
        RETURN 'null';
    ELSE
        RAISE VALUE_ERROR;
    END IF;
END ASSERT_BOOLEAN;

---------------------------------------------------------------------
--< ENABLE_OBJECT >
---------------------------------------------------------------------
-- Purpose: Enable or disable REST access to an object in the current parsing
-- schema. Object type, alias, and auth settings pass through to ORDS.
    PROCEDURE ENABLE_OBJECT (
        P_ENABLED          IN                 VARCHAR2 DEFAULT 'TRUE',
        P_SCHEMA           IN                 VARCHAR2,
        P_OBJECT           IN                 VARCHAR2,
        P_OBJECT_TYPE      IN                 VARCHAR2,
        P_OBJECT_ALIAS     IN                 VARCHAR2,
        P_AUTO_REST_AUTH   IN                 VARCHAR2 DEFAULT 'TRUE'
    ) IS
        L_CODE     CLOB;
        L_RESULT   VARCHAR2(32767);
    BEGIN
        APEX_DEBUG.ENTER (
            'enable_object'    ,
            'p_enabled'        , P_ENABLED          ,
            'p_schema'         , P_SCHEMA           ,
            'p_object'         , P_OBJECT           ,
            'p_object_type'    , P_OBJECT_TYPE      ,
            'p_object_alias'   , P_OBJECT_ALIAS     ,
            'p_auto_rest_auth' , P_AUTO_REST_AUTH );

        L_CODE   := 'ORDS.ENABLE_OBJECT(p_enabled => ' ||ASSERT_BOOLEAN(P_ENABLED)||
                    ',p_schema => ' ||QUOTE_LITERAL(P_SCHEMA) ||
                    ',p_object => ' ||QUOTE_LITERAL(P_OBJECT) ||
                    ',p_object_type => ' ||QUOTE_LITERAL(P_OBJECT_TYPE) ||
                    ',p_object_alias => ' ||QUOTE_LITERAL(P_OBJECT_ALIAS) ||
                    ',p_auto_rest_auth => ' ||ASSERT_BOOLEAN(P_AUTO_REST_AUTH) ||');';

        IF L_CODE IS NOT NULL THEN
            L_RESULT   := RUN_PLSQL_IN_CURRENT_SCHEMA(P_CODE => L_CODE, P_PARSE_AS => P_SCHEMA);
        END IF;

    END ENABLE_OBJECT;

---------------------------------------------------------------------
--< ENABLE_SCHEMA >
---------------------------------------------------------------------
-- Purpose: Enable or disable ORDS access for the current parsing schema and
-- set its URL alias and authentication requirement. Optionally update the
-- workspace path prefix through the public instance-admin API.
    PROCEDURE ENABLE_SCHEMA (
        P_SCHEMA             IN                VARCHAR2,
        P_ENABLE_ACCESS      IN                BOOLEAN,
        P_SCHEMA_ALIAS       IN                VARCHAR2,
        P_AUTH_REQUIRED      IN                BOOLEAN,
        P_UPD_WS_PATH_PREFIX IN                BOOLEAN
    ) IS
        L_CODE     CLOB;
        L_RESULT   VARCHAR2(32767);
    BEGIN
        APEX_DEBUG.ENTER (
            'enable_schema'        ,
            'p_schema'             , P_SCHEMA,
            'p_enable_access'      , APEX_DEBUG.TOCHAR(P_ENABLE_ACCESS),
            'p_schema_alias'       , P_SCHEMA_ALIAS,
            'p_auth_required'      , APEX_DEBUG.TOCHAR(P_AUTH_REQUIRED),
            'p_upd_ws_path_prefix' , APEX_DEBUG.TOCHAR(P_UPD_WS_PATH_PREFIX ));

        L_CODE   := '
    ORDS.ENABLE_SCHEMA(p_enabled => ' || 
        CASE WHEN P_ENABLE_ACCESS THEN 'TRUE' ELSE 'FALSE' END || ',
                       p_schema => ' ||
        QUOTE_LITERAL(P_SCHEMA) || ',
                       p_url_mapping_type => ' ||
        QUOTE_LITERAL('BASE_PATH') || ',
                       p_url_mapping_pattern => ' ||
        QUOTE_LITERAL(P_SCHEMA_ALIAS) || ',
                       p_auto_rest_auth => ' ||
        CASE WHEN P_AUTH_REQUIRED THEN 'TRUE' ELSE 'FALSE' END || ');
    ';

        -- Execute as the object owner so ORDS applies the change in the
        -- correct schema context.
        L_RESULT   := RUN_PLSQL_IN_CURRENT_SCHEMA(P_CODE => L_CODE, P_PARSE_AS => P_SCHEMA);

        -- The workspace path prefix follows the alias only when the target
        -- is the workspace's default parsing schema.
        IF P_UPD_WS_PATH_PREFIX AND UPPER(P_SCHEMA) = UPPER(APEX_UTIL.GET_DEFAULT_SCHEMA) THEN
            EXECUTE IMMEDIATE
                'BEGIN APEX_INSTANCE_ADMIN.SET_WORKSPACE_PARAMETER('
                || 'p_workspace_id => :1, p_parameter => :2, p_value => :3); END;'
                USING APEX_CUSTOM_AUTH.GET_SECURITY_GROUP_ID,
                      'PATH_PREFIX',
                      P_SCHEMA_ALIAS;
        END IF;

    EXCEPTION

        WHEN DUP_VAL_ON_INDEX THEN
            APEX_ERROR.ADD_ERROR(
                P_MESSAGE => APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.DUPLICATE_SCHEMA_ALIAS'),
                P_DISPLAY_LOCATION => APEX_ERROR.C_INLINE_IN_NOTIFICATION );
    END ENABLE_SCHEMA;

---------------------------------------------------------------------
--< DROP_REST >
---------------------------------------------------------------------
-- Purpose: Disable ORDS for the current parsing schema and remove its REST definitions.
    PROCEDURE DROP_REST (
        P_SCHEMA IN   VARCHAR2
    ) IS
        L_CODE     CLOB;
        L_RESULT   VARCHAR2(32767);
    BEGIN
        IF APEX_APPLICATION.G_DEBUG THEN
            APEX_DEBUG.ENTER('drop_rest', 'p_schema', P_SCHEMA);
        END IF;

        L_CODE   := '
    ORDS.ENABLE_SCHEMA(p_enabled => FALSE,
                    p_schema => ' ||
        QUOTE_LITERAL(P_SCHEMA) ||
        ');
    ORDS.drop_rest_for_schema(p_schema => ' ||
        QUOTE_LITERAL(P_SCHEMA) ||
        ' );
    ';

        IF L_CODE IS NOT NULL THEN
            L_RESULT   := RUN_PLSQL_IN_CURRENT_SCHEMA(P_CODE => L_CODE, P_PARSE_AS => P_SCHEMA);
        END IF;

    END DROP_REST;

---------------------------------------------------------------------
--< ORDS_REPO_PRESENT >
---------------------------------------------------------------------
-- Purpose: Return 'TRUE' when the ORDS_METADATA.ORDS package is present, else
-- return 'FALSE'.
    FUNCTION ORDS_REPO_PRESENT RETURN VARCHAR2 IS
        L_EXISTS   VARCHAR2(10) := 'FALSE';
    BEGIN
        IF APEX_APPLICATION.G_DEBUG THEN
            APEX_DEBUG.ENTER('ords_repo_present');
        END IF;
        -- DBA_OBJECTS may be inaccessible in some contexts; treat lookup
        -- failure the same as an absent repository for feature gating.
        BEGIN
            SELECT 'TRUE'
              INTO L_EXISTS
              FROM SYS.ALL_OBJECTS
             WHERE OBJECT_NAME   = 'ORDS'
               AND OWNER         = 'ORDS_METADATA'
               AND OBJECT_TYPE   = 'PACKAGE';

        EXCEPTION
            WHEN OTHERS THEN
                L_EXISTS   := 'FALSE';
        END;

        RETURN L_EXISTS;
    END ORDS_REPO_PRESENT;

---------------------------------------------------------------------
--< ORDS_MIN_VER_MET >
---------------------------------------------------------------------
-- Purpose: Compare the installed ORDS major, minor, and patch versions with the
-- minimum supported release declared in the package specification.
    FUNCTION ORDS_MIN_VER_MET (
        P_CURRENT_VERSION IN   VARCHAR2
    ) RETURN VARCHAR2 IS
        L_MIN_VER_MET  VARCHAR2(10);
        L_CURRENT_MAJOR NUMBER;
        L_CURRENT_MINOR NUMBER;
        L_CURRENT_PATCH NUMBER;
    BEGIN
        IF APEX_APPLICATION.G_DEBUG THEN
            APEX_DEBUG.ENTER('ORDS_MIN_VER_MET', 'p_current_version', P_CURRENT_VERSION);
        END IF;

        IF P_CURRENT_VERSION IS NULL THEN
            RAISE_APPLICATION_ERROR(-20850, APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.CURR_VERSION_NULL'));
        END IF;

        L_MIN_VER_MET := 'FALSE';

        -- ORDS version strings can include a build suffix; compare their first
        -- three numeric components as major.minor.patch.
        IF NOT REGEXP_LIKE(P_CURRENT_VERSION, '^[0-9]+(\.[0-9]+){2}') THEN
            RETURN L_MIN_VER_MET;
        END IF;

        L_CURRENT_MAJOR := TO_NUMBER(REGEXP_SUBSTR(P_CURRENT_VERSION, '[0-9]+', 1, 1));
        L_CURRENT_MINOR := TO_NUMBER(REGEXP_SUBSTR(P_CURRENT_VERSION, '[0-9]+', 1, 2));
        L_CURRENT_PATCH := TO_NUMBER(REGEXP_SUBSTR(P_CURRENT_VERSION, '[0-9]+', 1, 3));

        IF L_CURRENT_MAJOR > RWS_REST_WS.GC_ORDS_MAJOR
           OR (L_CURRENT_MAJOR = RWS_REST_WS.GC_ORDS_MAJOR
               AND L_CURRENT_MINOR > RWS_REST_WS.GC_ORDS_MINOR)
           OR (L_CURRENT_MAJOR = RWS_REST_WS.GC_ORDS_MAJOR
               AND L_CURRENT_MINOR = RWS_REST_WS.GC_ORDS_MINOR
               AND L_CURRENT_PATCH >= RWS_REST_WS.GC_ORDS_PATCH)
        THEN
            L_MIN_VER_MET := 'TRUE';
        END IF;

        RETURN L_MIN_VER_MET;

    EXCEPTION
        WHEN VALUE_ERROR THEN
            RETURN 'FALSE';

    END ORDS_MIN_VER_MET;


---------------------------------------------------------------------
--< MODULE_IS_PROTECTED >
---------------------------------------------------------------------
-- Purpose: Determine whether the module's routes are covered by REST privileges.
-- Return 'F' for fully protected, 'P' for partially protected, and 'N'
-- when no matching protection is found. P_MODULE_ID is the module ID.
    FUNCTION MODULE_IS_PROTECTED (
        P_MODULE_ID IN   NUMBER
    ) RETURN VARCHAR2 AS

        L_PRIVILEGE_COUNT   NUMBER;
        L_PARTIAL           VARCHAR2(1) := 'N';
        L_FULL              VARCHAR2(1) := 'Y';
    BEGIN

        -- A privilege explicitly attached to the module protects all of
        -- its routes, so no per-route mapping checks are needed.
        SELECT COUNT(*)
          INTO L_PRIVILEGE_COUNT
          FROM APEX_COLLECTIONS
         WHERE COLLECTION_NAME   = 'ORDS_PRIVILEGE_MODULES'
           AND N002              = P_MODULE_ID;

        IF L_PRIVILEGE_COUNT > 0 THEN
            RETURN 'F'; 
        END IF;

        -- A mapping that covers the module base path protects the module
        -- as a whole (wildcards are translated to SQL LIKE wildcards).
        SELECT COUNT(*)
          INTO L_PRIVILEGE_COUNT
          FROM APEX_COLLECTIONS M, 
               APEX_COLLECTIONS PM
         WHERE M.COLLECTION_NAME    = 'ORDS_MODULES'
           AND PM.COLLECTION_NAME   = 'ORDS_PRIVILEGE_MAPPINGS'
           AND M.N001               = P_MODULE_ID
           AND M.C002 LIKE REPLACE(PM.C002, '*', '%');

        IF L_PRIVILEGE_COUNT > 0 THEN
            RETURN 'F'; 
        END IF;

        -- Otherwise inspect each effective module/template URI and track
        -- whether all or only some routes match a privilege pattern.
        FOR R_U IN (
            SELECT M.C002 || T.C001 URI
              FROM APEX_COLLECTIONS M,
                   APEX_COLLECTIONS T
             WHERE M.COLLECTION_NAME      = 'ORDS_MODULES'
               AND T.COLLECTION_NAME (+)  = 'ORDS_TEMPLATES'
               AND M.N001                 = P_MODULE_ID
               AND M.N001                 = T.N002 (+)
        ) LOOP
            SELECT COUNT(*)
              INTO L_PRIVILEGE_COUNT
              FROM APEX_COLLECTIONS PM
             WHERE PM.COLLECTION_NAME   = 'ORDS_PRIVILEGE_MAPPINGS'
               AND R_U.URI LIKE REPLACE(PM.C002, '*', '%');

            IF L_PRIVILEGE_COUNT > 0 THEN
                L_PARTIAL   := 'Y';
            ELSE
                L_FULL   := 'N';
            END IF;

        END LOOP;

        IF L_FULL = 'Y' THEN
            RETURN 'F';
        END IF;
        IF L_PARTIAL = 'Y' THEN
            RETURN 'P';
        END IF;

        RETURN 'N';
    END MODULE_IS_PROTECTED;

---------------------------------------------------------------------
--< TEMPLATE_IS_PROTECTED >
---------------------------------------------------------------------
-- Purpose: Determine whether a template's route is covered by REST privileges.
-- Return 'F' for fully protected, 'P' for partially protected, and 'N'
-- when no matching protection is found. P_TEMPLATE_ID is the template ID.
    FUNCTION TEMPLATE_IS_PROTECTED (
        P_TEMPLATE_ID IN   NUMBER
    ) RETURN VARCHAR2 AS

        L_PRIVILEGE_COUNT   NUMBER;
        L_PARTIAL           VARCHAR2(1) := 'N';
        L_FULL              VARCHAR2(1) := 'Y';
    BEGIN
        -- Resolve the template's parent module and full URI before testing
        -- module-wide and URI-specific privilege mappings.
        FOR R_MT IN (
            SELECT M.N001   MODULE_ID,
                   M.C002 || T.C001 URI
              FROM APEX_COLLECTIONS M,
                   APEX_COLLECTIONS T
             WHERE M.COLLECTION_NAME   = 'ORDS_MODULES'
               AND T.COLLECTION_NAME   = 'ORDS_TEMPLATES'
               AND T.N001              = P_TEMPLATE_ID
               AND M.N001              = T.N002
        ) LOOP

            -- A privilege attached to the parent module covers this route.
            SELECT COUNT(*)
              INTO L_PRIVILEGE_COUNT
              FROM APEX_COLLECTIONS
             WHERE COLLECTION_NAME   = 'ORDS_PRIVILEGE_MODULES'
               AND N002              = R_MT.MODULE_ID;

            IF L_PRIVILEGE_COUNT > 0 THEN
                RETURN 'F'; 
            END IF;

            -- A mapping that covers the parent module path also protects
            -- every route beneath it.
            SELECT COUNT(*)
              INTO L_PRIVILEGE_COUNT
              FROM APEX_COLLECTIONS M,
                   APEX_COLLECTIONS PM
             WHERE M.COLLECTION_NAME    = 'ORDS_MODULES'
               AND PM.COLLECTION_NAME   = 'ORDS_PRIVILEGE_MAPPINGS'
               AND M.N001               = R_MT.MODULE_ID
               AND M.C002 LIKE REPLACE(PM.C002, '*', '%');

            IF L_PRIVILEGE_COUNT > 0 THEN
                RETURN 'F'; 
            END IF;

            -- Finally test mappings against this template's full URI.
            SELECT COUNT(*)
              INTO L_PRIVILEGE_COUNT
              FROM APEX_COLLECTIONS PM
             WHERE PM.COLLECTION_NAME   = 'ORDS_PRIVILEGE_MAPPINGS'
               AND R_MT.URI LIKE REPLACE(PM.C002, '*', '%');

            IF L_PRIVILEGE_COUNT > 0 THEN
                L_PARTIAL   := 'Y';
            ELSE
                L_FULL   := 'N';
            END IF;

        END LOOP;

        IF L_FULL = 'Y' THEN
            RETURN 'F';
        END IF;
        IF L_PARTIAL = 'Y' THEN
            RETURN 'P';
        END IF;

        RETURN 'N';
    END TEMPLATE_IS_PROTECTED;

---------------------------------------------------------------------
--< GET_DB_TYPE >
---------------------------------------------------------------------
-- Purpose: Return the current container type (CDB, PDB$SEED, PDB, or NONE).
    FUNCTION GET_DB_TYPE RETURN VARCHAR2 AS
        L_DB_TYPE   VARCHAR2(10);
        EX_USERENV_ERR EXCEPTION;
        PRAGMA EXCEPTION_INIT ( EX_USERENV_ERR, -2003 );
    BEGIN
        SELECT DECODE(SYS_CONTEXT('USERENV', 'CON_ID'), 1, 'CDB', '2', 'PDB$SEED', 'PDB') TYPE
          INTO L_DB_TYPE
          FROM SYS.DUAL;

        RETURN L_DB_TYPE;
    EXCEPTION
        WHEN EX_USERENV_ERR THEN 
            RETURN 'NONE';
    END GET_DB_TYPE;

---------------------------------------------------------------------
--< GET_ORDS_VERSION >
---------------------------------------------------------------------
-- Purpose: Return the installed ORDS version in the current parsing schema,
-- or the zero version when ORDS metadata is unavailable.
    FUNCTION GET_ORDS_VERSION (
        P_PARSE_AS IN VARCHAR2
    ) RETURN VARCHAR2 IS
    BEGIN
        ASSERT_CURRENT_SCHEMA(P_PARSE_AS);
        RETURN ORDS_METADATA.ORDS.INSTALLED_VERSION;
    EXCEPTION
        WHEN OTHERS THEN RETURN '0.0.0.0.0.0';
    END GET_ORDS_VERSION;

---------------------------------------------------------------------
--< VALIDATE_URI >
---------------------------------------------------------------------
-- Purpose: Validate an ORDS URI template or route pattern and return any
-- validation messages; NULL indicates that no validation errors occurred.
    FUNCTION VALIDATE_URI (
        P_URI_TEMPLATE IN   VARCHAR2
    ) RETURN VARCHAR2 AS

        TYPE CHAR_ARRAY_T IS
            TABLE OF VARCHAR2(32767);

        L_ERROR_MESSAGE   VARCHAR2(32767);

        ---------------------------------------------------------------------
        --< SPLIT >
        ---------------------------------------------------------------------
        -- Purpose: Split P_STRING at each P_DELIMITER and return all tokens.
        -- Parameters: P_STRING is the source text; P_DELIMITER separates tokens.
        -- Returns: The resulting tokens as a character array.
        FUNCTION SPLIT (
            P_STRING      IN          VARCHAR2,
            P_DELIMITER   IN          VARCHAR2
        ) RETURN CHAR_ARRAY_T IS

            L_ARRAY   CHAR_ARRAY_T := CHAR_ARRAY_T();
            L_I         PLS_INTEGER := 0;
            L_LIST    VARCHAR2(32767) := P_STRING;
        BEGIN
            -- Extend once per delimiter and append the final remainder,
            -- preserving empty segments for the caller's validation.
            LOOP
                L_I   := INSTR(L_LIST, P_DELIMITER);
                IF L_I > 0 THEN
                    L_ARRAY.EXTEND(1);
                    L_ARRAY(L_ARRAY.LAST)   := SUBSTR(L_LIST, 1, L_I - 1);

                    L_LIST                  := SUBSTR(L_LIST, L_I + LENGTH(P_DELIMITER));
                ELSE
                    L_ARRAY.EXTEND(1);
                    L_ARRAY(L_ARRAY.LAST)   := L_LIST;
                    RETURN L_ARRAY;
                END IF;

            END LOOP;
        END SPLIT;

        ---------------------------------------------------------------------
        --< CONTAINS_QUERY_STRING >
        ---------------------------------------------------------------------
        -- Purpose: Identify query-string parameter syntax in P_STRING.
        -- Parameters: P_STRING is the URI text to inspect.
        -- Returns: TRUE when query-string parameter syntax is present.
        FUNCTION CONTAINS_QUERY_STRING (
            P_STRING IN   VARCHAR2
        ) RETURN BOOLEAN IS
        BEGIN
            RETURN REGEXP_INSTR(P_STRING, '\?(.[^=]*)\=') > 0;
        END CONTAINS_QUERY_STRING;

        ---------------------------------------------------------------------
        --< CONTAINS_URI_VARIABLE >
        ---------------------------------------------------------------------
        -- Purpose: Identify brace-delimited URI variables in P_STRING.
        -- Parameters: P_STRING is the URI text to inspect.
        -- Returns: TRUE when a brace-delimited variable is present.
        FUNCTION CONTAINS_URI_VARIABLE (
            P_STRING IN   VARCHAR2
        ) RETURN BOOLEAN IS
        BEGIN
            RETURN REGEXP_INSTR(P_STRING, '\{(.*)\}') > 0;
        END CONTAINS_URI_VARIABLE;

        ---------------------------------------------------------------------
        --< GET_URI_VARIABLES >
        ---------------------------------------------------------------------
        -- Purpose: Extract brace-delimited URI variable tokens from P_STRING.
        -- Parameters: P_STRING is the URI text to inspect.
        -- Returns: Candidate variable tokens as a character array.
        FUNCTION GET_URI_VARIABLES (
            P_STRING IN   VARCHAR2
        ) RETURN CHAR_ARRAY_T IS
            L_COUNT   NUMBER;
            L_ARRAY   CHAR_ARRAY_T := CHAR_ARRAY_T();
        BEGIN
            -- The expression returns both brace-delimited candidates and
            -- surrounding text, allowing malformed braces to fail the
            -- same token validation as malformed variable names.
            L_COUNT   := REGEXP_COUNT(P_STRING, '[{][^{}]*[}]?|[^{}]*[}]', 1); 
            FOR L_I IN 1..L_COUNT LOOP
                L_ARRAY.EXTEND(1);
                L_ARRAY(L_ARRAY.LAST)   := REGEXP_SUBSTR(P_STRING, '[{][^{}]*[}]?|[^{}]*[}]', 1, L_I); 

            END LOOP;

            RETURN L_ARRAY;
        END GET_URI_VARIABLES;

        ---------------------------------------------------------------------
        --< URI_VARIABLE_IS_VALID >
        ---------------------------------------------------------------------
        -- Purpose: Check whether P_STRING is a valid brace-delimited variable.
        -- Parameters: P_STRING is the candidate variable token.
        -- Returns: TRUE when the token follows the supported variable syntax.
        FUNCTION URI_VARIABLE_IS_VALID (
            P_STRING IN   VARCHAR2
        ) RETURN BOOLEAN IS
        BEGIN
            RETURN REGEXP_INSTR(P_STRING, '^\{([a-zA-Z][a-zA-Z0-9\_\-]*)\}$') > 0;
        END URI_VARIABLE_IS_VALID;

        ---------------------------------------------------------------------
        --< CONTAINS_NAMED_PATTERN >
        ---------------------------------------------------------------------
        -- Purpose: Detect colon syntax in any slash-delimited route segment.
        -- Parameters: P_STRING is the URI text to inspect.
        -- Returns: TRUE when a segment uses named route syntax.
        FUNCTION CONTAINS_NAMED_PATTERN (
            P_STRING IN   VARCHAR2
        ) RETURN BOOLEAN IS
            L_PATTERNS   CHAR_ARRAY_T;
        BEGIN
            L_PATTERNS   := SPLIT(P_STRING, '/');

            FOR L_I IN 1..L_PATTERNS.COUNT LOOP
                IF SUBSTR(L_PATTERNS(L_I), 1, 1) = ':' THEN
                    RETURN TRUE;
                END IF;
            END LOOP;

            RETURN FALSE;
        END CONTAINS_NAMED_PATTERN;

        ---------------------------------------------------------------------
        --< IS_VALID_NAMED_PATTERN >
        ---------------------------------------------------------------------
        -- Purpose: Check whether P_STRING is a valid ORDS named route segment.
        -- Parameters: P_STRING is the candidate route segment.
        -- Returns: TRUE when the segment follows supported route syntax.
        FUNCTION IS_VALID_NAMED_PATTERN (
            P_STRING IN   VARCHAR2
        ) RETURN BOOLEAN IS
        BEGIN
            RETURN REGEXP_COUNT(P_STRING, '^\:([a-zA-Z][a-zA-Z0-9\_\-]*)[\?\*]?$') > 0;
        END IS_VALID_NAMED_PATTERN;

        ---------------------------------------------------------------------
        --< IS_URI_TEMPLATE_PATTERN >
        ---------------------------------------------------------------------
        -- Purpose: Check URI-template syntax and record variable syntax errors.
        -- Returns: TRUE when P_URI_TEMPLATE uses query-style template syntax.
        FUNCTION IS_URI_TEMPLATE_PATTERN RETURN BOOLEAN IS
            L_IS_VALID   BOOLEAN := TRUE;
            L_IS_URI     BOOLEAN := FALSE;
            L_URI_VARS   CHAR_ARRAY_T;
        BEGIN
            -- Query-style templates use ?name=... syntax and may include
            -- brace variables; colon-prefixed route segments belong to the
            -- separate route-pattern grammar.
            IF CONTAINS_NAMED_PATTERN(P_URI_TEMPLATE) THEN
                RETURN FALSE;
            END IF;

            IF ( INSTR(P_URI_TEMPLATE, '?') > 0 ) THEN

                IF ( CONTAINS_QUERY_STRING(P_URI_TEMPLATE) ) THEN
                    L_IS_URI   := TRUE;

                    IF ( CONTAINS_URI_VARIABLE(P_URI_TEMPLATE) ) THEN
                        L_URI_VARS   := GET_URI_VARIABLES(P_URI_TEMPLATE);
                        FOR L_I IN 1..L_URI_VARS.COUNT LOOP
                            IF ( NOT URI_VARIABLE_IS_VALID(L_URI_VARS(L_I)) ) THEN
                                L_IS_VALID   := FALSE;
                            END IF;
                        END LOOP;

                        IF NOT L_IS_VALID THEN
                            L_ERROR_MESSAGE   := L_ERROR_MESSAGE ||
                            ' ' ||
                            APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.VARIABLE_SYNTAX_ERROR');
                        END IF;

                    END IF;

                END IF;

            END IF;

            RETURN L_IS_URI;
        END IS_URI_TEMPLATE_PATTERN;

        ---------------------------------------------------------------------
        --< IS_URI_ROUTE_PATTERN >
        ---------------------------------------------------------------------
        -- Purpose: Check route-pattern syntax and accumulate validation messages.
        -- Returns: TRUE when the route pattern is valid.
        FUNCTION IS_URI_ROUTE_PATTERN RETURN BOOLEAN IS

            L_TOKEN_ARRAY               CHAR_ARRAY_T;
            L_IS_NAMED_PATTERN          BOOLEAN := FALSE;
            L_NAMED_PARAMETER_INVALID   BOOLEAN := FALSE;
            L_QM_ERROR                  BOOLEAN := FALSE;
            L_LITERAL_ERROR             BOOLEAN := FALSE;
            L_GLOB_ERROR                BOOLEAN := FALSE;
        BEGIN
            -- Route patterns are validated segment by segment. Optional
            -- parameters and a bare glob are only valid at the final segment.
            IF ( CONTAINS_QUERY_STRING(P_URI_TEMPLATE) ) THEN
                L_ERROR_MESSAGE   := L_ERROR_MESSAGE ||
                ' ' ||
                APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.NO_QUERY_STRING_IN_ROUTE_PATTERN');
            END IF;

            L_TOKEN_ARRAY   := SPLIT(P_URI_TEMPLATE, '/');

            FOR L_I IN 1..L_TOKEN_ARRAY.COUNT LOOP

                L_IS_NAMED_PATTERN   := FALSE;

                IF ( SUBSTR(L_TOKEN_ARRAY(L_I), 1, 1) = ':' ) THEN
                    L_IS_NAMED_PATTERN   := TRUE;

                    IF ( NOT IS_VALID_NAMED_PATTERN(L_TOKEN_ARRAY(L_I)) ) THEN
                        L_NAMED_PARAMETER_INVALID   := TRUE;
                    END IF;

                END IF;

                IF ( SUBSTR(L_TOKEN_ARRAY(L_I), -1) = '?' ) THEN

                    IF ( NOT L_IS_NAMED_PATTERN ) THEN

                        L_LITERAL_ERROR   := TRUE;
                    ELSE

                        IF L_I != L_TOKEN_ARRAY.COUNT THEN
                            L_QM_ERROR   := TRUE;
                        END IF;
                    END IF;
                END IF;

                IF ( SUBSTR(L_TOKEN_ARRAY(L_I), -1) = '*' ) THEN

                    IF ( NOT L_IS_NAMED_PATTERN ) THEN

                        IF L_TOKEN_ARRAY(L_I) != '*' THEN

                            L_LITERAL_ERROR   := TRUE;
                        ELSE

                            IF L_I != L_TOKEN_ARRAY.COUNT THEN
                                L_GLOB_ERROR   := TRUE;
                            END IF;
                        END IF;

                    END IF;
                END IF;

                IF ( NOT L_IS_NAMED_PATTERN ) THEN

                    IF ( REGEXP_COUNT(L_TOKEN_ARRAY(L_I), '^(.[^]:@!#&''+,;="\.\*\(\)\?\$\[ ]*)$') = 0 ) THEN
                        L_LITERAL_ERROR   := TRUE;
                    END IF;
                END IF;

            END LOOP;

            -- Convert collected flags into user-facing localized messages.
            IF L_NAMED_PARAMETER_INVALID THEN
                L_ERROR_MESSAGE   := L_ERROR_MESSAGE ||
                ' ' ||
                APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.NO_QUERY_STRING_IN_ROUTE_PATTERN');
            END IF;

            IF L_QM_ERROR THEN
                L_ERROR_MESSAGE   := L_ERROR_MESSAGE ||
                ' ' ||
                APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.OPTIONAL_CHAR_MUST_BE_LAST');
            END IF;

            IF L_LITERAL_ERROR THEN
                L_ERROR_MESSAGE   := L_ERROR_MESSAGE ||
                ' ' ||
                APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.INVALID_CHARS_IN_LITERAL');
            END IF;

            IF L_GLOB_ERROR THEN
                L_ERROR_MESSAGE   := L_ERROR_MESSAGE ||
                ' ' ||
                APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.GLOB_MUST_BE_LAST');
            END IF;

            RETURN TRUE;
        END IS_URI_ROUTE_PATTERN;

    BEGIN
        L_ERROR_MESSAGE   := NULL;

        -- Accumulate all applicable diagnostics so the caller can display
        -- them together rather than stopping at the first malformed part.
        IF P_URI_TEMPLATE IS NULL THEN
            L_ERROR_MESSAGE   := APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.TEMPLATE_MAY_NOT_BE_NULL');

        END IF;

        -- ORDS supports both query-style URI templates and route patterns;
        -- the helpers distinguish the syntax and append detailed messages.
        IF IS_URI_TEMPLATE_PATTERN THEN
            NULL; 
        ELSIF IS_URI_ROUTE_PATTERN THEN
            NULL;
        ELSE
            L_ERROR_MESSAGE   := L_ERROR_MESSAGE ||
            ' ' ||
            APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.NOT_URI_OR_ROUTE');
        END IF;

        -- Empty path segments from repeated slashes are rejected for either
        -- syntax after the format-specific checks have run.
        IF ( INSTR(P_URI_TEMPLATE, '//') > 0 ) THEN
            L_ERROR_MESSAGE   := L_ERROR_MESSAGE ||
            ' ' ||
            APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.NO_MORE_THAN_ONE_FORWARD_SLASH');
        END IF;

        RETURN L_ERROR_MESSAGE;
    END VALIDATE_URI;

---------------------------------------------------------------------
--< INSTALL_DEMO_TABLES >
---------------------------------------------------------------------
-- Purpose: Install the EMP and DEPT demonstration objects and sample data.
PROCEDURE INSTALL_DEMO_TABLES (
    P_SCHEMA IN VARCHAR2 DEFAULT NULL )
IS
    L_SCHEMA        VARCHAR2(128) := coalesce(P_SCHEMA, SYS_CONTEXT('USERENV', 'CURRENT_SCHEMA'));
    L_OBJECT_COUNT  PLS_INTEGER;
BEGIN
    ASSERT_CURRENT_SCHEMA(L_SCHEMA);

    -- Avoid replacing objects that may belong to the schema owner.
        SELECT CASE WHEN EXISTS (
                                     SELECT 1
                                         FROM USER_OBJECTS
                                        WHERE OBJECT_NAME IN ('DEPT', 'EMP', 'DEPT_SEQ', 'EMP_SEQ', 'DEPT_TRG1', 'EMP_TRG1')
                             ) THEN 1
                             ELSE 0
                     END
      INTO L_OBJECT_COUNT
            FROM SYS.DUAL;

    IF L_OBJECT_COUNT > 0 THEN
        RAISE_APPLICATION_ERROR(-20851,
            APEX_LANG.GET_MESSAGE(p_name => 'REST_WS.DEMO_OBJECT_NAMES_EXIST'));
    END IF;

    EXECUTE IMMEDIATE q'~
        CREATE TABLE DEPT (
            DEPTNO NUMBER(2) CONSTRAINT DEPT_PK PRIMARY KEY,
            DNAME  VARCHAR2(14),
            LOC    VARCHAR2(13)
        )~';

    EXECUTE IMMEDIATE q'~
        INSERT ALL
            INTO DEPT VALUES (10, 'ACCOUNTING', 'NEW YORK')
            INTO DEPT VALUES (20, 'RESEARCH',   'DALLAS')
            INTO DEPT VALUES (30, 'SALES',      'CHICAGO')
            INTO DEPT VALUES (40, 'OPERATIONS', 'BOSTON')
        SELECT 1 FROM SYS.DUAL~';

    EXECUTE IMMEDIATE q'~
        CREATE TABLE EMP (
            EMPNO    NUMBER(4) CONSTRAINT EMP_PK PRIMARY KEY,
            ENAME    VARCHAR2(10),
            JOB      VARCHAR2(9),
            MGR      NUMBER(4) CONSTRAINT EMP_MGR_FK REFERENCES EMP,
            HIREDATE DATE,
            SAL      NUMBER(7, 2),
            COMM     NUMBER(7, 2),
            DEPTNO   NUMBER(2) CONSTRAINT EMP_DEPT_FK REFERENCES DEPT
        )~';

    EXECUTE IMMEDIATE q'~
        INSERT ALL
            INTO EMP VALUES (7839, 'KING',   'PRESIDENT', NULL, DATE '1981-11-17', 5000, NULL, 10)
            INTO EMP VALUES (7698, 'BLAKE',  'MANAGER',   7839, DATE '1981-05-01', 2850, NULL, 30)
            INTO EMP VALUES (7782, 'CLARK',  'MANAGER',   7839, DATE '1981-06-09', 2450, NULL, 10)
            INTO EMP VALUES (7566, 'JONES',  'MANAGER',   7839, DATE '1981-04-02', 2975, NULL, 20)
            INTO EMP VALUES (7788, 'SCOTT',  'ANALYST',   7566, DATE '1982-12-09', 3000, NULL, 20)
            INTO EMP VALUES (7902, 'FORD',   'ANALYST',   7566, DATE '1981-12-03', 3000, NULL, 20)
            INTO EMP VALUES (7369, 'SMITH',  'CLERK',     7902, DATE '1980-12-17',  800, NULL, 20)
            INTO EMP VALUES (7499, 'ALLEN',  'SALESMAN',  7698, DATE '1981-02-20', 1600,  300, 30)
            INTO EMP VALUES (7521, 'WARD',   'SALESMAN',  7698, DATE '1981-02-22', 1250,  500, 30)
            INTO EMP VALUES (7654, 'MARTIN', 'SALESMAN',  7698, DATE '1981-09-28', 1250, 1400, 30)
            INTO EMP VALUES (7844, 'TURNER', 'SALESMAN',  7698, DATE '1981-09-08', 1500,    0, 30)
            INTO EMP VALUES (7876, 'ADAMS',  'CLERK',     7788, DATE '1983-01-12', 1100, NULL, 20)
            INTO EMP VALUES (7900, 'JAMES',  'CLERK',     7698, DATE '1981-12-03',  950, NULL, 30)
            INTO EMP VALUES (7934, 'MILLER', 'CLERK',     7782, DATE '1982-01-23', 1300, NULL, 10)
        SELECT 1 FROM SYS.DUAL~';

    EXECUTE IMMEDIATE 'CREATE SEQUENCE EMP_SEQ START WITH 8000';
    EXECUTE IMMEDIATE 'CREATE SEQUENCE DEPT_SEQ START WITH 50';

    EXECUTE IMMEDIATE q'~
        CREATE TRIGGER EMP_TRG1
        BEFORE INSERT ON EMP
        FOR EACH ROW
        WHEN (NEW.EMPNO IS NULL)
        BEGIN
            SELECT EMP_SEQ.NEXTVAL INTO :NEW.EMPNO FROM SYS.DUAL;
        END;~';

    EXECUTE IMMEDIATE q'~
        CREATE TRIGGER DEPT_TRG1
        BEFORE INSERT ON DEPT
        FOR EACH ROW
        WHEN (NEW.DEPTNO IS NULL)
        BEGIN
            SELECT DEPT_SEQ.NEXTVAL INTO :NEW.DEPTNO FROM SYS.DUAL;
        END;~';
END INSTALL_DEMO_TABLES;

    ---------------------------------------------------------------------
    --< REMOVE_DEMO_TABLES >
    ---------------------------------------------------------------------
    -- Purpose: Remove the EMP and DEPT demonstration objects and data.
    -- Parameters: P_SCHEMA is the current parsing schema; defaults to current schema.
    -----------------------------------------------------------------------
PROCEDURE REMOVE_DEMO_TABLES (
    P_SCHEMA IN VARCHAR2 DEFAULT NULL )
IS
    L_SCHEMA VARCHAR2(128) := coalesce(P_SCHEMA, SYS_CONTEXT('USERENV', 'CURRENT_SCHEMA'));
BEGIN
    ASSERT_CURRENT_SCHEMA(L_SCHEMA);

    -- Dropping the tables also drops their triggers and referential constraints.
    BEGIN
        EXECUTE IMMEDIATE 'DROP TABLE EMP CASCADE CONSTRAINTS';
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -942 THEN -- ORA-00942: table or view does not exist
                RAISE;
            END IF;
    END;

    BEGIN
        EXECUTE IMMEDIATE 'DROP TABLE DEPT CASCADE CONSTRAINTS';
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -942 THEN -- ORA-00942: table or view does not exist
                RAISE;
            END IF;
    END;

    BEGIN
        EXECUTE IMMEDIATE 'DROP SEQUENCE EMP_SEQ';
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -2289 THEN -- ORA-02289: sequence does not exist
                RAISE;
            END IF;
    END;

    BEGIN
        EXECUTE IMMEDIATE 'DROP SEQUENCE DEPT_SEQ';
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -2289 THEN -- ORA-02289: sequence does not exist
                RAISE;
            END IF;
    END;
END REMOVE_DEMO_TABLES;


---------------------------------------------------------------------
--< INSTALL_DEMO_REST_SERVICE >
---------------------------------------------------------------------
-- Purpose: Install the sample ORDS HR module and EMP/DEPT demonstration data.
-- Parameters: P_SCHEMA is the current parsing schema; defaults to current schema.
-----------------------------------------------------------------------
PROCEDURE INSTALL_DEMO_REST_SERVICE (
    P_SCHEMA IN VARCHAR2 DEFAULT NULL )
IS
    L_SCHEMA VARCHAR2(128) := coalesce(P_SCHEMA, SYS_CONTEXT('USERENV', 'CURRENT_SCHEMA'));
    L_SERVICE_DEFINITION CLOB :=
q'!
BEGIN
  ORDS.DEFINE_MODULE(
      p_module_name    => 'oracle.example.hr',
      p_base_path      => '/hr/',
      p_items_per_page => 25,
      p_status         => 'PUBLISHED',
      p_comments       => NULL);

  ORDS.DEFINE_TEMPLATE(
      p_module_name    => 'oracle.example.hr',
      p_pattern        => 'empsec/:empname',
      p_priority       => 0,
      p_etag_type      => 'HASH',
      p_etag_query     => NULL,
      p_comments       => NULL);

  ORDS.DEFINE_HANDLER(
      p_module_name    => 'oracle.example.hr',
      p_pattern        => 'empsec/:empname',
      p_method         => 'GET',
      p_source_type    => 'json/collection',
      p_items_per_page => 25,
      p_mimes_allowed  => '',
      p_comments       => NULL,
      p_source         => 
'select empno, ename, deptno, job from emp 
	where ((select job from emp where ename = :empname) IN (''PRESIDENT'', ''MANAGER'')) 
    OR  
    (deptno = (select deptno from emp where ename = :empname)) 
order by deptno, ename
');

  ORDS.DEFINE_TEMPLATE(
      p_module_name    => 'oracle.example.hr',
      p_pattern        => 'empsecformat/:empname',
      p_priority       => 0,
      p_etag_type      => 'HASH',
      p_etag_query     => NULL,
      p_comments       => NULL);

  ORDS.DEFINE_HANDLER(
      p_module_name    => 'oracle.example.hr',
      p_pattern        => 'empsecformat/:empname',
      p_method         => 'GET',
      p_source_type    => 'plsql/block',
      p_items_per_page => 25,
      p_mimes_allowed  => '',
      p_comments       => NULL,
      p_source         => 
'DECLARE
  l_prev_dept_no     number;
  l_total_rows     number;
  l_dept_loc        varchar2(20);
  l_dept_name       varchar2(20);

  CURSOR         cs_getemps is select * from emp 
                             start with ename = :empname
                           connect by prior empno = mgr
                             order siblings by deptno, ename;
BEGIN
  sys.htp.htmlopen;
  sys.htp.headopen;
  sys.htp.title(''Hierarchical Department Report for Employee ''||wwv_flow_escape.html(:empname));
  sys.htp.headclose;
  sys.htp.bodyopen;

  for r_employee in cs_getemps 
  loop
      if r_employee.deptno != l_prev_dept_no or l_prev_dept_no is null then
          select dname, loc 
            into l_dept_name, l_dept_loc 
            from dept 
           where deptno = r_employee.deptno;

          if l_prev_dept_no is not null then
              sys.htp.print(''</ul>'');
          end if;

          sys.htp.print(''Department '' || wwv_flow_escape.html(l_dept_name) || '' located in '' || wwv_flow_escape.html(l_dept_loc) || ''<p/>'');
          sys.htp.print(''<ul>'');
      end if;

      sys.htp.print(''<li>'' || wwv_flow_escape.html(r_employee.ename) || '', ''  || wwv_flow_escape.html(r_employee.empno) || '', '' || 
                        wwv_flow_escape.html(r_employee.job) || '', '' || wwv_flow_escape.html(r_employee.sal) || ''</li>'');

      l_prev_dept_no := r_employee.deptno;
      l_total_rows := cs_getemps%ROWCOUNT;

  end loop;

  if l_total_rows > 0 then
      sys.htp.print(''</ul>'');
  end if;

  sys.htp.bodyclose;
  sys.htp.htmlclose;
END;');

  ORDS.DEFINE_TEMPLATE(
      p_module_name    => 'oracle.example.hr',
      p_pattern        => 'employees/',
      p_priority       => 0,
      p_etag_type      => 'HASH',
      p_etag_query     => NULL,
      p_comments       => NULL);

  ORDS.DEFINE_HANDLER(
      p_module_name    => 'oracle.example.hr',
      p_pattern        => 'employees/',
      p_method         => 'GET',
      p_source_type    => 'json/collection',
      p_items_per_page => 25,
      p_mimes_allowed  => '',
      p_comments       => NULL,
      p_source         => 
'select empno "$uri", rn, empno, ename, job, hiredate, mgr, sal, comm, deptno
  from (
       select emp.*
            , row_number() over (order by empno) rn
         from emp
       ) tmp');

  ORDS.DEFINE_TEMPLATE(
      p_module_name    => 'oracle.example.hr',
      p_pattern        => 'version/',
      p_priority       => 0,
      p_etag_type      => 'HASH',
      p_etag_query     => NULL,
      p_comments       => NULL);

  ORDS.DEFINE_HANDLER(
      p_module_name    => 'oracle.example.hr',
      p_pattern        => 'version/',
      p_method         => 'GET',
      p_source_type    => 'plsql/block',
      p_items_per_page => 25,
      p_mimes_allowed  => '',
      p_comments       => NULL,
      p_source         => 
'begin 
 sys.htp.p(''{"version": "23.1"}'');
end;');

  ORDS.DEFINE_TEMPLATE(
      p_module_name    => 'oracle.example.hr',
      p_pattern        => 'employees/:id',
      p_priority       => 0,
      p_etag_type      => 'HASH',
      p_etag_query     => NULL,
      p_comments       => NULL);

  ORDS.DEFINE_HANDLER(
      p_module_name    => 'oracle.example.hr',
      p_pattern        => 'employees/:id',
      p_method         => 'GET',
      p_source_type    => 'json/item',
      p_items_per_page => 25,
      p_mimes_allowed  => '',
      p_comments       => NULL,
      p_source         => 
'select * from emp
where empno = :id');

  ORDS.DEFINE_HANDLER(
      p_module_name    => 'oracle.example.hr',
      p_pattern        => 'employees/:id',
      p_method         => 'PUT',
      p_source_type    => 'plsql/block',
      p_items_per_page => 25,
      p_mimes_allowed  => '',
      p_comments       => NULL,
      p_source         => 
'begin
    update emp set ename = :ename, job = :job, hiredate = :hiredate, mgr = :mgr, sal = :sal, comm = :comm, deptno = :deptno
    where empno = :id;
    :status := 200;
    :location := :id;
exception
    when others then
        :status := 400;
        sys.htp.p( sys.htf.escape_sc(sqlerrm) );
end;');

  ORDS.DEFINE_PARAMETER(
      p_module_name        => 'oracle.example.hr',
      p_pattern            => 'employees/:id',
      p_method             => 'PUT',
      p_name               => 'X-APEX-FORWARD',
      p_bind_variable_name => 'location',
      p_source_type        => 'HEADER',
      p_param_type         => 'STRING',
      p_access_method      => 'OUT',
      p_comments           => NULL);

  ORDS.DEFINE_PARAMETER(
      p_module_name        => 'oracle.example.hr',
      p_pattern            => 'employees/:id',
      p_method             => 'PUT',
      p_name               => 'ID',
      p_bind_variable_name => 'id',
      p_source_type        => 'HEADER',
      p_param_type         => 'STRING',
      p_access_method      => 'IN',
      p_comments           => NULL);

  ORDS.DEFINE_PARAMETER(
      p_module_name        => 'oracle.example.hr',
      p_pattern            => 'employees/:id',
      p_method             => 'PUT',
      p_name               => 'X-APEX-STATUS-CODE',
      p_bind_variable_name => 'status',
      p_source_type        => 'HEADER',
      p_param_type         => 'INT',
      p_access_method      => 'OUT',
      p_comments           => NULL);

  ORDS.DEFINE_TEMPLATE(
      p_module_name    => 'oracle.example.hr',
      p_pattern        => 'empinfo/',
      p_priority       => 0,
      p_etag_type      => 'HASH',
      p_etag_query     => NULL,
      p_comments       => NULL);

  ORDS.DEFINE_HANDLER(
      p_module_name    => 'oracle.example.hr',
      p_pattern        => 'empinfo/',
      p_method         => 'GET',
      p_source_type    => 'json/collection',
      p_items_per_page => 25,
      p_mimes_allowed  => '',
      p_comments       => NULL,
      p_source         => 
'select * from emp');

  ORDS.DEFINE_TEMPLATE(
      p_module_name    => 'oracle.example.hr',
      p_pattern        => 'emp_post_example/',
      p_priority       => 0,
      p_etag_type      => 'HASH',
      p_etag_query     => NULL,
      p_comments       => NULL);

  ORDS.DEFINE_HANDLER(
      p_module_name    => 'oracle.example.hr',
      p_pattern        => 'emp_post_example/',
      p_method         => 'POST',
      p_source_type    => 'plsql/block',
      p_mimes_allowed  => '',
      p_comments       => NULL,
      p_source         => 
'DECLARE
 new_id integer;
 current_date date;
BEGIN
    select sysdate into current_date from dual;
    insert into emp 
     (empno, ename, job, mgr, hiredate, sal, comm, deptno)
    VALUES
     (null, :ename, :ejob, :mgr, current_date, :sal, :comm, :deptno)
    returning empno into new_id;
    :status_code := 201;
    :forward_location := ''../employees/''||new_id;
exception
  WHEN VALUE_ERROR
        THEN
            :errmsg := ''SALARY must be a number.'';
            :status_code := 400;
 when others then 
	:status_code := 400;
	:errmsg := sqlerrm;
end;');

  ORDS.DEFINE_PARAMETER(
      p_module_name        => 'oracle.example.hr',
      p_pattern            => 'emp_post_example/',
      p_method             => 'POST',
      p_name               => 'ErrorMessage',
      p_bind_variable_name => 'errmsg',
      p_source_type        => 'RESPONSE',
      p_param_type         => 'STRING',
      p_access_method      => 'OUT',
      p_comments           => NULL);

  ORDS.DEFINE_PARAMETER(
      p_module_name        => 'oracle.example.hr',
      p_pattern            => 'emp_post_example/',
      p_method             => 'POST',
      p_name               => 'EmpName',
      p_bind_variable_name => 'ename',
      p_source_type        => 'HEADER',
      p_param_type         => 'STRING',
      p_access_method      => 'IN',
      p_comments           => NULL);

  ORDS.DEFINE_PARAMETER(
      p_module_name        => 'oracle.example.hr',
      p_pattern            => 'emp_post_example/',
      p_method             => 'POST',
      p_name               => 'EmpJob',
      p_bind_variable_name => 'ejob',
      p_source_type        => 'HEADER',
      p_param_type         => 'STRING',
      p_access_method      => 'IN',
      p_comments           => NULL);

  ORDS.DEFINE_PARAMETER(
      p_module_name        => 'oracle.example.hr',
      p_pattern            => 'emp_post_example/',
      p_method             => 'POST',
      p_name               => 'EmpMgr',
      p_bind_variable_name => 'mgr',
      p_source_type        => 'HEADER',
      p_param_type         => 'INT',
      p_access_method      => 'IN',
      p_comments           => NULL);

  ORDS.DEFINE_PARAMETER(
      p_module_name        => 'oracle.example.hr',
      p_pattern            => 'emp_post_example/',
      p_method             => 'POST',
      p_name               => 'EmpSal',
      p_bind_variable_name => 'sal',
      p_source_type        => 'HEADER',
      p_param_type         => 'INT',
      p_access_method      => 'IN',
      p_comments           => NULL);

  ORDS.DEFINE_PARAMETER(
      p_module_name        => 'oracle.example.hr',
      p_pattern            => 'emp_post_example/',
      p_method             => 'POST',
      p_name               => 'EmpComm',
      p_bind_variable_name => 'comm',
      p_source_type        => 'HEADER',
      p_param_type         => 'INT',
      p_access_method      => 'IN',
      p_comments           => NULL);

  ORDS.DEFINE_PARAMETER(
      p_module_name        => 'oracle.example.hr',
      p_pattern            => 'emp_post_example/',
      p_method             => 'POST',
      p_name               => 'EmpDept',
      p_bind_variable_name => 'deptno',
      p_source_type        => 'HEADER',
      p_param_type         => 'INT',
      p_access_method      => 'IN',
      p_comments           => NULL);

COMMIT;

END;
!';
BEGIN
    ASSERT_CURRENT_SCHEMA(L_SCHEMA);
    REMOVE_DEMO_TABLES(P_SCHEMA => L_SCHEMA);
    INSTALL_DEMO_TABLES(P_SCHEMA => L_SCHEMA);
    INSTALL_IN_SCHEMA(P_CODE => L_SERVICE_DEFINITION, P_SCHEMA => L_SCHEMA);
END INSTALL_DEMO_REST_SERVICE;

---------------------------------------------------------------------
--< INSTALL_IN_SCHEMA >
---------------------------------------------------------------------
-- Purpose: Execute a PL/SQL installation block in the current parsing schema.
-- Parameters: P_CODE is the block; P_SCHEMA must be the current parsing schema.
-----------------------------------------------------------------------
PROCEDURE INSTALL_IN_SCHEMA (
    P_CODE   IN CLOB,
    P_SCHEMA IN VARCHAR2 )
IS
    L_RESULT  VARCHAR2(32767);
BEGIN
    APEX_DEBUG.ENTER (
        'install_in_schema' ,
        'p_code'            , SYS.DBMS_LOB.SUBSTR(P_CODE , 1000) ,
        'p_schema'          , P_SCHEMA );

    -- The workspace-schema assertion is performed before parsing code
    -- under that schema's identity.
    ASSERT_CURRENT_SCHEMA(P_SCHEMA);

    L_RESULT := RUN_PLSQL_IN_CURRENT_SCHEMA (
        P_CODE     => P_CODE,
        P_PARSE_AS => P_SCHEMA );
END INSTALL_IN_SCHEMA;

END RWS_REST_WS;
/
