REPORT zr_mass_vf11_reversal.

TABLES vbrk.

DATA gv_block_title TYPE c LENGTH 50.

SELECTION-SCREEN BEGIN OF BLOCK b01 WITH FRAME TITLE gv_block_title.
  SELECT-OPTIONS s_vbeln FOR vbrk-vbeln OBLIGATORY.
  PARAMETERS p_fkdat TYPE sy-datum DEFAULT sy-datum.
  PARAMETERS p_test  TYPE abap_bool AS CHECKBOX DEFAULT abap_true.
SELECTION-SCREEN END OF BLOCK b01.

INITIALIZATION.
  gv_block_title = 'Seleção de faturas para estorno VF11'.

CLASS lcl_mass_vf11_reversal DEFINITION FINAL.
  PUBLIC SECTION.
    METHODS run.

  PRIVATE SECTION.
    TYPES:
      BEGIN OF ty_log,
        vbeln        TYPE vbrk-vbeln,
        status       TYPE char10,
        reversal_doc TYPE vbrk-vbeln,
        msgty        TYPE bapireturn1-type,
        message      TYPE string,
      END OF ty_log,
      ty_t_log TYPE STANDARD TABLE OF ty_log WITH EMPTY KEY,
      ty_t_return TYPE STANDARD TABLE OF bapireturn1 WITH EMPTY KEY,
      ty_t_success TYPE STANDARD TABLE OF bapivbrksuccess WITH EMPTY KEY,
      ty_t_vbeln TYPE STANDARD TABLE OF vbrk-vbeln WITH EMPTY KEY.

    METHODS get_billing_documents
      RETURNING VALUE(rt_vbeln) TYPE ty_t_vbeln.

    METHODS cancel_billing_document
      IMPORTING
        i_vbeln TYPE vbrk-vbeln
      CHANGING
        ct_log  TYPE ty_t_log.

    METHODS has_error
      IMPORTING
        it_return TYPE ty_t_return
      RETURNING
        VALUE(rv_has_error) TYPE abap_bool.

    METHODS append_return_messages
      IMPORTING
        i_vbeln        TYPE vbrk-vbeln
        i_status       TYPE char10
        i_reversal_doc TYPE vbrk-vbeln
        it_return      TYPE ty_t_return
      CHANGING
        ct_log         TYPE ty_t_log.

    METHODS display_log
      IMPORTING
        it_log TYPE ty_t_log.
ENDCLASS.

CLASS lcl_mass_vf11_reversal IMPLEMENTATION.
  METHOD run.
    DATA(lt_vbeln) = get_billing_documents( ).
    DATA lt_log TYPE ty_t_log.

    IF lt_vbeln IS INITIAL.
      APPEND VALUE ty_log(
        status  = 'ERRO'
        message = 'Nenhuma fatura encontrada para os critérios informados.' ) TO lt_log.
      display_log( lt_log ).
      RETURN.
    ENDIF.

    LOOP AT lt_vbeln INTO DATA(lv_vbeln).
      cancel_billing_document(
        EXPORTING
          i_vbeln = lv_vbeln
        CHANGING
          ct_log  = lt_log ).
    ENDLOOP.

    display_log( lt_log ).
  ENDMETHOD.

  METHOD get_billing_documents.
    SELECT vbeln
      FROM vbrk
      INTO TABLE @rt_vbeln
      WHERE vbeln IN @s_vbeln
      ORDER BY vbeln.
  ENDMETHOD.

  METHOD cancel_billing_document.
    DATA lt_return  TYPE ty_t_return.
    DATA lt_success TYPE ty_t_success.
    DATA lv_reversal_doc TYPE vbrk-vbeln.

    CALL FUNCTION 'BAPI_BILLINGDOC_CANCEL1'
      EXPORTING
        billingdocument = i_vbeln
        billingdate     = p_fkdat
        testrun         = p_test
        no_commit       = abap_true
      TABLES
        return          = lt_return
        success         = lt_success.

    IF lt_success IS NOT INITIAL.
      lv_reversal_doc = lt_success[ 1 ]-bill_doc.
    ENDIF.

    IF has_error( lt_return ) = abap_true.
      IF p_test = abap_false.
        CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'.
      ENDIF.

      append_return_messages(
        EXPORTING
          i_vbeln        = i_vbeln
          i_status       = 'ERRO'
          i_reversal_doc = lv_reversal_doc
          it_return      = lt_return
        CHANGING
          ct_log         = ct_log ).
      RETURN.
    ENDIF.

    IF p_test = abap_false.
      CALL FUNCTION 'BAPI_TRANSACTION_COMMIT'
        EXPORTING
          wait = abap_true.
    ENDIF.

    IF lt_return IS INITIAL.
      APPEND VALUE ty_log(
        vbeln        = i_vbeln
        status       = COND #( WHEN p_test = abap_true THEN 'SIMULADO' ELSE 'ESTORNADO' )
        reversal_doc = lv_reversal_doc
        message      = COND string(
          WHEN p_test = abap_true THEN 'Simulação executada sem mensagens de erro.'
          ELSE 'Estorno executado sem mensagens de erro.' ) ) TO ct_log.
    ELSE.
      append_return_messages(
        EXPORTING
          i_vbeln        = i_vbeln
          i_status       = COND #( WHEN p_test = abap_true THEN 'SIMULADO' ELSE 'ESTORNADO' )
          i_reversal_doc = lv_reversal_doc
          it_return      = lt_return
        CHANGING
          ct_log         = ct_log ).
    ENDIF.
  ENDMETHOD.

  METHOD has_error.
    LOOP AT it_return ASSIGNING FIELD-SYMBOL(<ls_return>).
      IF <ls_return>-type = 'E' OR <ls_return>-type = 'A' OR <ls_return>-type = 'X'.
        rv_has_error = abap_true.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD append_return_messages.
    LOOP AT it_return ASSIGNING FIELD-SYMBOL(<ls_return>).
      APPEND VALUE ty_log(
        vbeln        = i_vbeln
        status       = i_status
        reversal_doc = i_reversal_doc
        msgty        = <ls_return>-type
        message      = COND string(
          WHEN <ls_return>-message IS NOT INITIAL THEN <ls_return>-message
          ELSE |{ <ls_return>-id } { <ls_return>-number }| ) ) TO ct_log.
    ENDLOOP.
  ENDMETHOD.

  METHOD display_log.
    FORMAT COLOR COL_HEADING.
    WRITE: / 'Fatura', 15 'Status', 28 'Doc. Estorno', 45 'Tipo', 52 'Mensagem'.
    FORMAT COLOR OFF.
    ULINE.

    LOOP AT it_log INTO DATA(ls_log).
      WRITE: / ls_log-vbeln UNDER 'Fatura',
               ls_log-status UNDER 'Status',
               ls_log-reversal_doc UNDER 'Doc. Estorno',
               ls_log-msgty UNDER 'Tipo',
               ls_log-message UNDER 'Mensagem'.
    ENDLOOP.
  ENDMETHOD.
ENDCLASS.

START-OF-SELECTION.
  NEW lcl_mass_vf11_reversal( )->run( ).
