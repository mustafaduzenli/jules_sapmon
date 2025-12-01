REPORT zmon_error_report.

*---------------------------------------------------------------------*
* Error & Problem Report (The View)
*---------------------------------------------------------------------*

TABLES: zmon_error. " Dictionary reference

SELECTION-SCREEN BEGIN OF BLOCK b1 WITH FRAME TITLE text-001.
SELECT-OPTIONS: s_date FOR zmon_error-log_date,
                s_sys  FOR zmon_error-system_id.
PARAMETERS: p_open AS CHECKBOX DEFAULT 'X'. " Show only open problems
SELECTION-SCREEN END OF BLOCK b1.

DATA: go_alv TYPE REF TO cl_salv_table.
DATA: gt_out TYPE STANDARD TABLE OF zmon_error.

START-OF-SELECTION.
  PERFORM get_data.
  PERFORM display_data.

*---------------------------------------------------------------------*
* Form GET_DATA
*---------------------------------------------------------------------*
FORM get_data.
  " SELECT * FROM zmon_error INTO TABLE gt_out WHERE log_date IN s_date AND system_id IN s_sys.

  " Mock Data for visualization
  APPEND VALUE #( system_id = 'ECC' interface = 'INVOICE' msg_text = 'Doc locked' status = 'N' ) TO gt_out.
ENDFORM.

*---------------------------------------------------------------------*
* Form DISPLAY_DATA
*---------------------------------------------------------------------*
FORM display_data.
  TRY.
      cl_salv_table=>factory(
        IMPORTING
          r_salv_table = go_alv
        CHANGING
          t_table      = gt_out ).

      " Enable functions
      DATA(lo_functions) = go_alv->get_functions( ).
      lo_functions->set_all( abap_true ).

      go_alv->display( ).
    CATCH cx_salv_msg.
      WRITE: / 'ALV Error'.
  ENDTRY.
ENDFORM.
