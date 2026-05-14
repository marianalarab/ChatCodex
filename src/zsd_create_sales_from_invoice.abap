REPORT zsd_create_sales_from_invoice.

*---------------------------------------------------------------------*
* Cria ordens de venda com referência a faturas informadas em planilha.
*
* Layout esperado da primeira aba da planilha XLSX:
*   Linha 1: cabeçalho com as colunas REFOBJKEY e PARTN_NUMB
*   Demais linhas: número da fatura e parceiro emissor da ordem
*---------------------------------------------------------------------*

TYPES: BEGIN OF ty_input,
         row_number TYPE i,
         refobjkey  TYPE bapisdhd1-refobjkey,
         partn_numb TYPE bapiparnr-partn_numb,
       END OF ty_input.

TYPES: BEGIN OF ty_result,
         row_number    TYPE i,
         refobjkey     TYPE bapisdhd1-refobjkey,
         partn_numb    TYPE bapiparnr-partn_numb,
         salesdocument TYPE vbeln_va,
         status        TYPE char1,
         message       TYPE string,
       END OF ty_result.

TYPES ty_input_tab  TYPE STANDARD TABLE OF ty_input WITH EMPTY KEY.
TYPES ty_result_tab TYPE STANDARD TABLE OF ty_result WITH EMPTY KEY.

CONSTANTS: gc_refobjtype TYPE bapisdhd1-refobjtype VALUE 'VBRK',
           gc_doc_type   TYPE bapisdhd1-doc_type   VALUE 'ZNC4',
           gc_sales_org  TYPE bapisdhd1-sales_org  VALUE 'CO10',
           gc_distr_chan TYPE bapisdhd1-distr_chan VALUE '99',
           gc_division   TYPE bapisdhd1-division   VALUE '20',
           gc_ord_reason TYPE bapisdhd1-ord_reason VALUE '103',
           gc_partn_role TYPE bapiparnr-partn_role VALUE 'AG'.

SELECTION-SCREEN BEGIN OF BLOCK b01 WITH FRAME TITLE TEXT-t01.
  PARAMETERS p_file TYPE string LOWER CASE OBLIGATORY.
  PARAMETERS p_test TYPE abap_bool AS CHECKBOX DEFAULT abap_true.
SELECTION-SCREEN END OF BLOCK b01.

CLASS lcl_app DEFINITION FINAL.
  PUBLIC SECTION.
    METHODS run
      IMPORTING
        i_file     TYPE string
        i_test_run TYPE abap_bool.

    METHODS select_file
      CHANGING
        c_file TYPE string.

  PRIVATE SECTION.
    METHODS upload_xlsx
      IMPORTING
        i_file           TYPE string
      RETURNING
        VALUE(r_xstring) TYPE xstring.

    METHODS read_input
      IMPORTING
        i_xstring      TYPE xstring
        i_documentname TYPE string
      RETURNING
        VALUE(rt_data) TYPE ty_input_tab.

    METHODS create_documents
      IMPORTING
        it_data    TYPE ty_input_tab
        i_test_run TYPE abap_bool
      RETURNING
        VALUE(rt_result) TYPE ty_result_tab.

    METHODS create_document
      IMPORTING
        is_data          TYPE ty_input
        i_test_run       TYPE abap_bool
      RETURNING
        VALUE(rs_result) TYPE ty_result.

    METHODS display_result
      IMPORTING
        it_result TYPE ty_result_tab.
ENDCLASS.

CLASS lcl_app IMPLEMENTATION.
  METHOD run.
    DATA(lt_data) = read_input(
      i_xstring      = upload_xlsx( i_file )
      i_documentname = i_file ).

    IF lt_data IS INITIAL.
      MESSAGE 'Nenhum registro válido foi encontrado na planilha.' TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    DATA(lt_result) = create_documents(
      it_data    = lt_data
      i_test_run = i_test_run ).

    display_result( lt_result ).
  ENDMETHOD.

  METHOD select_file.
    DATA lt_files TYPE filetable.
    DATA lv_rc    TYPE i.

    cl_gui_frontend_services=>file_open_dialog(
      EXPORTING
        window_title      = 'Selecione a planilha XLSX'
        file_filter       = 'Excel (*.xlsx)|*.xlsx|'
        multiselection    = abap_false
      CHANGING
        file_table        = lt_files
        rc                = lv_rc
      EXCEPTIONS
        file_open_dialog_failed = 1
        cntl_error              = 2
        error_no_gui            = 3
        not_supported_by_gui    = 4
        OTHERS                  = 5 ).

    IF sy-subrc = 0 AND lv_rc = 1.
      READ TABLE lt_files INDEX 1 INTO DATA(ls_file).
      IF sy-subrc = 0.
        c_file = ls_file-filename.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD upload_xlsx.
    DATA lt_bin TYPE solix_tab.
    DATA lv_len TYPE i.

    cl_gui_frontend_services=>gui_upload(
      EXPORTING
        filename   = i_file
        filetype   = 'BIN'
      IMPORTING
        filelength = lv_len
      CHANGING
        data_tab   = lt_bin
      EXCEPTIONS
        file_open_error         = 1
        file_read_error         = 2
        no_batch                = 3
        gui_refuse_filetransfer = 4
        invalid_type            = 5
        no_authority            = 6
        unknown_error           = 7
        bad_data_format         = 8
        header_not_allowed      = 9
        separator_not_allowed   = 10
        header_too_long         = 11
        unknown_dp_error        = 12
        access_denied           = 13
        dp_out_of_memory        = 14
        disk_full               = 15
        dp_timeout              = 16
        not_supported_by_gui    = 17
        error_no_gui            = 18
        OTHERS                  = 19 ).

    IF sy-subrc <> 0.
      MESSAGE ID sy-msgid TYPE sy-msgty NUMBER sy-msgno
        WITH sy-msgv1 sy-msgv2 sy-msgv3 sy-msgv4.
    ENDIF.

    CALL FUNCTION 'SCMS_BINARY_TO_XSTRING'
      EXPORTING
        input_length = lv_len
      IMPORTING
        buffer       = r_xstring
      TABLES
        binary_tab   = lt_bin
      EXCEPTIONS
        failed       = 1
        OTHERS       = 2.

    IF sy-subrc <> 0.
      MESSAGE 'Não foi possível converter o arquivo XLSX para XSTRING.' TYPE 'E'.
    ENDIF.
  ENDMETHOD.

  METHOD read_input.
    DATA(lo_excel) = NEW cl_fdt_xl_spreadsheet(
      document_name = i_documentname
      xdocument     = i_xstring ).

    lo_excel->if_fdt_doc_spreadsheet~get_worksheet_names(
      IMPORTING
        worksheet_names = DATA(lt_worksheets) ).

    READ TABLE lt_worksheets INDEX 1 INTO DATA(lv_worksheet).
    IF sy-subrc <> 0.
      MESSAGE 'A planilha não possui abas para leitura.' TYPE 'E'.
    ENDIF.

    DATA(lo_worksheet) = lo_excel->if_fdt_doc_spreadsheet~get_itab_from_worksheet( lv_worksheet ).
    FIELD-SYMBOLS <lt_worksheet> TYPE STANDARD TABLE.
    ASSIGN lo_worksheet->* TO <lt_worksheet>.
    IF <lt_worksheet> IS NOT ASSIGNED.
      MESSAGE 'Não foi possível ler a primeira aba da planilha.' TYPE 'E'.
    ENDIF.

    DATA lv_ref_col   TYPE i.
    DATA lv_partn_col TYPE i.
    DATA lv_row       TYPE i.

    LOOP AT <lt_worksheet> ASSIGNING FIELD-SYMBOL(<ls_row>).
      lv_row = sy-tabix.

      IF lv_row = 1.
        DO.
          ASSIGN COMPONENT sy-index OF STRUCTURE <ls_row> TO FIELD-SYMBOL(<lv_header>).
          IF sy-subrc <> 0.
            EXIT.
          ENDIF.

          DATA(lv_header) = to_upper( condense( val = CONV string( <lv_header> ) ) ).
          CASE lv_header.
            WHEN 'REFOBJKEY' OR 'NUMERO DA FATURA' OR 'NÚMERO DA FATURA'.
              lv_ref_col = sy-index.
            WHEN 'PARTN_NUMB' OR 'PARCEIRO'.
              lv_partn_col = sy-index.
          ENDCASE.
        ENDDO.

        IF lv_ref_col IS INITIAL OR lv_partn_col IS INITIAL.
          MESSAGE 'Cabeçalho obrigatório não encontrado: informe REFOBJKEY e PARTN_NUMB.' TYPE 'E'.
        ENDIF.
        CONTINUE.
      ENDIF.

      ASSIGN COMPONENT lv_ref_col OF STRUCTURE <ls_row> TO FIELD-SYMBOL(<lv_refobjkey>).
      ASSIGN COMPONENT lv_partn_col OF STRUCTURE <ls_row> TO FIELD-SYMBOL(<lv_partn_numb>).
      IF sy-subrc <> 0.
        CONTINUE.
      ENDIF.

      DATA(lv_refobjkey)  = condense( val = CONV string( <lv_refobjkey> ) ).
      DATA(lv_partn_numb) = condense( val = CONV string( <lv_partn_numb> ) ).

      IF lv_refobjkey IS INITIAL AND lv_partn_numb IS INITIAL.
        CONTINUE.
      ENDIF.

      IF lv_refobjkey IS INITIAL OR lv_partn_numb IS INITIAL.
        MESSAGE |Linha { lv_row }: REFOBJKEY e PARTN_NUMB devem estar preenchidos.| TYPE 'E'.
      ENDIF.

      APPEND VALUE ty_input(
        row_number = lv_row
        refobjkey  = lv_refobjkey
        partn_numb = lv_partn_numb ) TO rt_data.
    ENDLOOP.
  ENDMETHOD.

  METHOD create_documents.
    LOOP AT it_data INTO DATA(ls_data).
      APPEND create_document(
        is_data    = ls_data
        i_test_run = i_test_run ) TO rt_result.
    ENDLOOP.
  ENDMETHOD.

  METHOD create_document.
    DATA ls_header   TYPE bapisdhd1.
    DATA ls_headerx  TYPE bapisdhd1x.
    DATA lt_partners TYPE STANDARD TABLE OF bapiparnr.
    DATA lt_return   TYPE STANDARD TABLE OF bapiret2.
    DATA lv_vbeln    TYPE vbeln_va.

    rs_result-row_number = is_data-row_number.
    rs_result-refobjkey  = is_data-refobjkey.
    rs_result-partn_numb = is_data-partn_numb.

    ls_header-refobjtype = gc_refobjtype.
    ls_header-refobjkey  = is_data-refobjkey.
    ls_header-doc_type   = gc_doc_type.
    ls_header-sales_org  = gc_sales_org.
    ls_header-distr_chan = gc_distr_chan.
    ls_header-division   = gc_division.
    ls_header-ord_reason = gc_ord_reason.

    ls_headerx-updateflag = 'I'.
    ls_headerx-doc_type   = abap_true.
    ls_headerx-sales_org  = abap_true.
    ls_headerx-distr_chan = abap_true.
    ls_headerx-division   = abap_true.
    ls_headerx-ord_reason = abap_true.

    APPEND VALUE bapiparnr(
      partn_role = gc_partn_role
      partn_numb = is_data-partn_numb ) TO lt_partners.

    CALL FUNCTION 'SD_SALESDOCUMENT_CREATE'
      EXPORTING
        sales_header_in  = ls_header
        sales_header_inx = ls_headerx
      IMPORTING
        salesdocument_ex = lv_vbeln
      TABLES
        return           = lt_return
        sales_partners   = lt_partners.

    DATA(lv_has_error) = abap_false.
    LOOP AT lt_return ASSIGNING FIELD-SYMBOL(<ls_return>).
      IF <ls_return>-type CA 'AEX'.
        lv_has_error = abap_true.
        IF rs_result-message IS INITIAL.
          rs_result-message = <ls_return>-message.
        ELSE.
          rs_result-message = |{ rs_result-message } / { <ls_return>-message }|.
        ENDIF.
      ENDIF.
    ENDLOOP.

    IF lv_has_error = abap_true.
      CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'.
      rs_result-status = 'E'.
      IF rs_result-message IS INITIAL.
        rs_result-message = 'Erro ao criar ordem de venda.'.
      ENDIF.
      RETURN.
    ENDIF.

    rs_result-salesdocument = lv_vbeln.

    IF i_test_run = abap_true.
      CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'.
      rs_result-status  = 'S'.
      rs_result-message = |Simulação OK. Ordem { lv_vbeln } não foi gravada.|.
    ELSE.
      CALL FUNCTION 'BAPI_TRANSACTION_COMMIT'
        EXPORTING
          wait = abap_true.
      rs_result-status  = 'S'.
      rs_result-message = |Ordem { lv_vbeln } criada com sucesso.|.
    ENDIF.
  ENDMETHOD.

  METHOD display_result.
    DATA lt_result TYPE ty_result_tab.

    lt_result = it_result.

    TRY.
        cl_salv_table=>factory(
          IMPORTING
            r_salv_table = DATA(lo_alv)
          CHANGING
            t_table      = lt_result ).
        lo_alv->get_functions( )->set_all( abap_true ).
        lo_alv->display( ).
      CATCH cx_salv_msg INTO DATA(lx_salv).
        MESSAGE lx_salv->get_text( ) TYPE 'S' DISPLAY LIKE 'E'.
    ENDTRY.
  ENDMETHOD.
ENDCLASS.

AT SELECTION-SCREEN ON VALUE-REQUEST FOR p_file.
  NEW lcl_app( )->select_file( CHANGING c_file = p_file ).

START-OF-SELECTION.
  NEW lcl_app( )->run(
    i_file     = p_file
    i_test_run = p_test ).
