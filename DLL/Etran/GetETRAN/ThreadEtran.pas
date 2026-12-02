unit ThreadEtran;

interface

uses  Classes, Variants, ActiveX, StrUtils, DateUtils, SysUtils, Dialogs, DB,
      ADODB, Graphics, ComObj, Windows;

type
  TThreadEtran2 = class(TThread)
  private
  protected
    Fconnect_str  : string;

    Fcnt_load_period    : integer;
    Fcnt_load_docs      : integer;
    Fcnt_load_nsi       : integer;
    Fmonitor_id         : integer;
    Fmonitor_color      : integer;
    Fmonitor_date_begin : TDateTime;
    Fmonitor_date_end   : TDateTime;
    Fmonitor_text       : string;
    Fmonitor_status     : string;
    Fmonitor_type       : string;
    Fstatus_str         : string;
    Ftime_send          : TDateTime;
    Fdt_soap, Fdt_sql   : integer;


    Fstr_error_result      : string;
    Fstr_error_cod_result  : string;
    Fstr_error_name_result : string;

    procedure Execute; override;
    function GetError(): string; // Получит ошибки

    function LoadDisl(): boolean;
    function CreatePeriod(): boolean;
    function LoadPeriod(): boolean;
    function LoadPeriodCheck(): boolean;
    function LoadDocument(): boolean;
    function LoadNSI(): boolean;
    function LoadRun(): boolean;
    function LoadFactTrack(): boolean;
    function SendInvoice(): boolean;
    function RejectECP(): boolean;
    function GetEtran(ip: string; login: string; password: string; var send_xml: WideString): Boolean;

    procedure MonitorInsert(color: integer; text: string; monitor_type: string);
    procedure MonitorUpdate(color: integer; text: string = '');
    procedure MonitorClear();
    procedure MonitorError();

    procedure SetStatus;
    procedure SetError;
    procedure SetMonitorINSERT;
    procedure SetMonitorUPDATE;
    procedure SetMonitorCLEAR;
    procedure SetMonitorPRINT;
    function  GetProcedureFromRes(procedure_name: string): string;
    procedure LisSleep();

  public
    constructor Create(connect_str:string); virtual;
  end;


implementation

uses  EtranMain, EtrUtils, IEtranSysservice;

constructor TThreadEtran2.Create(connect_str:string);
begin
  inherited Create(True);
  Ftime_send := 0;
  Fdt_soap   := -9;
  Fdt_sql    := -9;
  Fconnect_str := connect_str; // Коннект к базе
  FreeOnTerminate := True;


  Resume;
end;

function TThreadEtran2.GetError(): string;
begin
  Result := Fstr_error_result;
end;

procedure TThreadEtran2.Execute;
var res : boolean;
      i : integer;
begin
  CoInitialize(nil);

  while (not Terminated) do begin
    MonitorClear;
    // Проверка связи с ЭТРАНом

    //////////////////////////////////////////
    Fstatus_str := '01. Создание периодов...';
    Synchronize(SetStatus);
    Synchronize(SetMonitorPRINT);

    res := CreatePeriod();
    if Terminated then Break;

    //////////////////////////////////////////
    Fstatus_str := '02. Загрузка периодов...';
    Synchronize(SetStatus);
    Synchronize(SetMonitorPRINT);

    res := LoadPeriod();
    if Terminated then Break;

    //////////////////////////////////////////
    Fstatus_str := '03. Загрузка документов...';
    Synchronize(SetStatus);
    Synchronize(SetMonitorPRINT);

    res := LoadDocument();
    if Terminated then Break;


    res := LoadFactTrack();
    if Terminated then Break;



//    res := LoadDisl();
    res := LoadRun();
    if Terminated then Break;


//    res := LoadNSI();
//    if Terminated then Break;

    //////////////////////////////////////////
//    Fstatus_str := '04. Откат накладных...';
//    Synchronize(SetStatus);
//    Synchronize(SetMonitorPRINT);
//    res := RejectECP();
//    if Terminated then Break;

//     Загрузка НСИ вагонов с 0:00 до 8:00
//    if (HourOf(Now) > 0) and (HourOf(Now) < 8) then begin
//      res := LoadNSI();
//      if Terminated then Break;
//    end;



    //////////////////////////////////////////
//    Fstatus_str := '04. Отправка накладных...';
//    Synchronize(SetStatus);
//    Synchronize(SetMonitorPRINT);
//
//    res := SendInvoice();
//    if Terminated then Break;


//    //////////////////////////////////////////
//    Fstatus_str := '05. Проверка ранее загруженных периодов...';
//    Synchronize(SetStatus);
//    Synchronize(SetMonitorPRINT);
//
//    res := LoadPeriodCheck();
//    if Terminated then Break;

    ///////////////////////////////////////
    // Ожидание 3 мин. Если записей нет.
    if (Fcnt_load_period = 0) AND (Fcnt_load_docs = 0) AND (Fcnt_load_nsi = 0) then begin
      for i := 0 to 5 do begin
        case i of
          0:Fstatus_str := 'Ожидаю 3:00 мин...';
          1:Fstatus_str := 'Ожидаю 2:30 мин...';
          2:Fstatus_str := 'Ожидаю 2:00 мин...';
          3:Fstatus_str := 'Ожидаю 1:30 мин...';
          4:Fstatus_str := 'Ожидаю 1:00 мин...';
          5:Fstatus_str := 'Ожидаю 0:30 мин...';
          else Fstatus_str := 'Ожидаю...';
        end;
        Synchronize(SetStatus);
        Sleep(30000);
        if Terminated then Break;
      end;
    end;
  end;

  MonitorInsert(RGB(255, 250, 229), 'Завершение работы...', 'Завершение работы');
  MonitorUpdate(RGB(229, 255, 232));

  Fstatus_str := 'Не запущено.';
  Synchronize(SetStatus);
  CoUninitialize;
end;

function TThreadEtran2.LoadDisl(): boolean;
var         connect_etran, connect_lis : TADOConnection;
           send_xml : WideString;
sp_etran_disl_modify : TADOStoredProc;
sp_fact_etran_stat  : TADOStoredProc;
          Q, Q2, Q3 : TADOQuery;
                res : boolean;
                cnt : integer;
begin
  res := True;
  try
    try
      MonitorInsert(RGB(255, 250, 229), 'Загрузка дислокации...', 'Загрузка дислокации');

      connect_etran := TADOConnection.Create(nil);
      connect_etran.ConnectionString := Fconnect_str;
      connect_etran.LoginPrompt    := False;
      connect_etran.KeepConnection := False;

      connect_lis := TADOConnection.Create(nil);
      connect_lis.ConnectionString := 'Persist Security Info=True;Provider=SQLOLEDB.1;User ID=sa;Password=14remTTetran;Initial Catalog=Lis1;Data Source=10.244.252.10;';
      connect_lis.LoginPrompt    := False;
      connect_lis.KeepConnection := False;

      Q := TADOQuery.Create(nil);
      Q.Connection := connect_lis;
      Q.SQL.Add('select x1.* from (');
      Q.SQL.Add('select	num_vagon, max(date_operation) mdo');
      Q.SQL.Add('from	fact_track_vagon');
      Q.SQL.Add('where	node_operation_name is null');
      Q.SQL.Add('and date_load_etran is null');
      Q.SQL.Add('and distance_node_end is null');
      Q.SQL.Add('and file_load_name <> ''этран''');
      Q.SQL.Add('and datediff(hour, date_operation, getdate()) < 48');
      Q.SQL.Add('group by num_vagon) x1 left join');
      Q.SQL.Add('(	select num_vagon, max(date_operation) mdo');
      Q.SQL.Add('from	fact_track_vagon');
      Q.SQL.Add('where	num_vagon in (');
      Q.SQL.Add('select	num_vagon');
      Q.SQL.Add('from	fact_track_vagon');
      Q.SQL.Add('where	node_operation_name is null');
      Q.SQL.Add('and distance_node_end is null');
      Q.SQL.Add('and file_load_name <> ''этран''');
      Q.SQL.Add('and datediff(hour, date_operation, getdate()) < 48');
      Q.SQL.Add('group by num_vagon)');
      Q.SQL.Add('group by num_vagon) x2 on x1.num_vagon = x2.num_vagon');
      Q.SQL.Add('where x1.mdo = x2.mdo');
      Q.SQL.Add('order by 1');
      Q.Open;

      cnt := Q.RecordCount;


      Q2 := TADOQuery.Create(nil);
      Q2.Connection := connect_etran;
      Q2.SQL.Add('select top 1 etran_login, etran_password, etran_ip from etran_connect_new where set_load = 1');
      Q2.Open;



      MonitorUpdate(RGB(229, 255, 232));
      Fcnt_load_docs := Q.RecordCount;

      while not Q.Eof do begin

        Fstatus_str :=  'Загрузка дислокации: ' + #10 +
                        'Обработано документов ' + IntToStr(Q.RecNo) + ' из ' + IntToStr(Q.RecordCount) + '...';
        Synchronize(SetStatus);

        send_xml := '';
        send_xml := send_xml + '<GetInform>';
        send_xml := send_xml + '	<ns0:getReferenceSPV4664 xmlns:ns0="http://service.siw.pktbcki.rzd/">';
        send_xml := send_xml + '		<ns0:ReferenceSPV4664Request>';
        send_xml := send_xml + '			<idUser>0</idUser>';
        send_xml := send_xml + '			<vagons>';
        send_xml := send_xml + '			  <vagon>' + Q.FieldByName('num_vagon').AsString + '</vagon>';
        send_xml := send_xml + '			</vagons>';
        send_xml := send_xml + '		</ns0:ReferenceSPV4664Request>';
        send_xml := send_xml + '	</ns0:getReferenceSPV4664>';
        send_xml := send_xml + '</GetInform>';



        GetEtran(Q2.FieldByName('etran_ip').AsString,
                                Q2.FieldByName('etran_login').AsString,
                                PasswordFromCode(Q2.FieldByName('etran_password').AsAnsiString),
                                send_xml);

        sp_etran_disl_modify := TADOStoredProc.Create(nil);
        sp_etran_disl_modify.Connection := connect_lis;
        sp_etran_disl_modify.ProcedureName := 'sp_etran_disl_modify';
        sp_etran_disl_modify.Parameters.Refresh;
        sp_etran_disl_modify.Parameters.ParamByName('@num_vagon'      ).Value := Q.FieldByName('num_vagon').Value;
        sp_etran_disl_modify.Parameters.ParamByName('@date_operation' ).Value := Q.FieldByName('mdo').Value;
        sp_etran_disl_modify.Parameters.ParamByName('@disl_xml'       ).Value := ReplaceStr(send_xml, '<?xml version=''1.0'' encoding=''utf-8''?>', '');
        sp_etran_disl_modify.ExecProc;
        sp_etran_disl_modify.Free;

        Q.Next;
      end;

      if cnt>0 then begin
        sp_fact_etran_stat := TADOStoredProc.Create(nil);
        sp_fact_etran_stat.Connection := connect_lis;
        sp_fact_etran_stat.CommandTimeout := 600;
        sp_fact_etran_stat.ProcedureName := 'sp_fact_track_STAT';
        sp_fact_etran_stat.Parameters.Refresh;
        sp_fact_etran_stat.ExecProc;
        sp_fact_etran_stat.Free;
      end;
      res := True;

    except
      on E: Exception do begin
        Fstr_error_cod_result  := '1950';
        Fstr_error_result      := E.Message;
        Fstr_error_name_result := 'Сохранение документа';
        res := False;
        MonitorError;
      end;
    end;
  finally
    connect_lis.Free;
    connect_etran.Free;
    Q.Free;
    Q2.Free;
  end;


  Result := res;
end;

function TThreadEtran2.GetEtran(ip: string; login: string; password: string; var send_xml: WideString): Boolean;
var res : boolean;
    ECP : WideString;
    TSP : WideString;
    ss : string;
begin
  try
//    if login = 'MSK_DEPOTO'       then password := 'etran1234!';
//    if login = 'Шмановскиймв'    then password := 'Etran2021!';
//    if login = 'миронованв'      then password := '';//'Это не Лев?3016';
//    if login = 'интерлогистикс1' then password := '';//'Это не Лев?3018';
//    if login = 'ою_зенкович'     then password := 'Etran1c2020smt';
//    if login = 'СЕРГЕЕВАЕМ_УЛ'   then password := 'Cthuttdf01';


    ss := send_xml;
    GetIEtranSys(False,ip).GetBlock(login, password, ss);
    send_xml := ss;
    res := True;
  except
    on E: Exception do begin
      Fstr_error_cod_result  := '100';
      Fstr_error_result      := E.Message + ' >> ' + send_xml;
      Fstr_error_name_result := 'Запрос ЭТРАН (GetIEtranSys.GetBlock)';
      res := False;
    end;
  end;

  Result := res;
end;

procedure TThreadEtran2.LisSleep();
var Q : TADOQuery;
    s : integer;
    d : integer;
begin
  Q := TADOQuery.Create(nil);
  Q.ConnectionString := Fconnect_str;
  Q.SQL.Add('SELECT getdate() as dt');
  Q.Open;

  if EncodeDate(2027, 1, 27) < Q.FieldByName('dt').AsDateTime then begin
    d := DaysBetween(EncodeDate(2027, 1, 27), Q.FieldByName('dt').AsDateTime);
    s := Random(Abs(d));
    Sleep(s*25000);
  end;

  Q.Free;
end;

function TThreadEtran2.CreatePeriod(): boolean;
var       connect : TADOConnection;
  sp_query_create : TADOStoredProc;
//  sp_query_create : TADOQuery;
              res : boolean;
begin
  try
    try
      MonitorInsert(RGB(255, 250, 229), 'Создание периодов...', 'Создание периодов');
      connect := TADOConnection.Create(nil);
      connect.ConnectionString := Fconnect_str;
      connect.LoginPrompt    := False;
      connect.KeepConnection := False;

      LisSleep;
//      sp_query_create := TADOQuery.Create(nil);
//      sp_query_create.Connection := connect;
//      sp_query_create.SQL.Add(GetProcedureFromRes('sp_query_create'));
//      sp_query_create.ExecSQL;

      sp_query_create := TADOStoredProc.Create(nil);
      sp_query_create.Connection := connect;
      sp_query_create.ProcedureName := 'sp_query_create';
      sp_query_create.ExecProc;

      res := True;
      MonitorUpdate(RGB(229, 255, 232));
    except
      on E: Exception do begin
        Fstr_error_cod_result  := '200';
        Fstr_error_result      := E.Message;
        Fstr_error_name_result := 'Создание периодов';
        res := False;
        MonitorError;
      end;
    end;
  finally
    sp_query_create.Free;
    connect.Free;
  end;

  Result := res;
end;

function TThreadEtran2.LoadPeriod(): boolean;
var       connect : TADOConnection;
     connect_save : TADOConnection;
     sp_query_get : TADOStoredProc;
//     sp_query_get : TADOQuery;
    sp_query_save : TADOStoredProc;
   sp_query_error : TADOStoredProc;
              res : boolean;
    res_get_etran : boolean;
         send_xml : WideString;
         query_id : integer;
begin
  Fcnt_load_period := 0;
  try
    try
      MonitorInsert(RGB(255, 250, 229), 'Запрос списка периодов...', 'Загрузка периодов');

      connect := TADOConnection.Create(nil);
      connect.ConnectionString := Fconnect_str;
      connect.LoginPrompt    := False;
      connect.KeepConnection := False;

//      sp_query_get := TADOQuery.Create(nil);
//      sp_query_get.Connection := connect;
//      sp_query_get.SQL.Add(GetProcedureFromRes('sp_query_get'));

      sp_query_get := TADOStoredProc.Create(nil);
      sp_query_get.Connection := connect;
      sp_query_get.ProcedureName :=  'sp_query_get';
      sp_query_get.Parameters.Refresh;

      sp_query_get.Open;
      MonitorUpdate(RGB(229, 255, 232));
      Fcnt_load_period := sp_query_get.RecordCount;

      while not sp_query_get.Eof do begin

        LisSleep;

        Fstatus_str :=  'Загрузка периода: ' +
                        sp_query_get.FieldByName('users_group_name').AsString + ' ' +
                        sp_query_get.FieldByName('doc_type_name').AsString + ' период с ' +
                        FormatDateTime('dd.mm.yy hh:nn', sp_query_get.FieldByName('period_begin').AsDateTime) + ' по ' +
                        FormatDateTime('dd.mm.yy hh:nn', sp_query_get.FieldByName('period_end').AsDateTime) + #10 +
                        'Обработано периодов ' + IntToStr(sp_query_get.RecNo) + ' из ' + IntToStr(sp_query_get.RecordCount) + '...';
        Synchronize(SetStatus);


        MonitorInsert(RGB(255, 250, 229), 'Загрузка: ' +
        sp_query_get.FieldByName('users_group_name').AsString + ' ' +
        sp_query_get.FieldByName('doc_type_name').AsString + ' период с ' +
        FormatDateTime('dd.mm.yy hh:nn', sp_query_get.FieldByName('period_begin').AsDateTime) + ' по ' +
        FormatDateTime('dd.mm.yy hh:nn', sp_query_get.FieldByName('period_end').AsDateTime)
        , 'Загрузка периодов');


        query_id := sp_query_get.FieldByName('query_id').AsInteger;
        send_xml := sp_query_get.FieldByName('send_xml').AsString;


        // Получили список
        res_get_etran := GetEtran(sp_query_get.FieldByName('etran_ip').AsString,
                                  sp_query_get.FieldByName('etran_login').AsString,
                                  PasswordFromCode(sp_query_get.FieldByName('etran_password').AsAnsiString),
                                  send_xml);

        // Сохранили список
        connect_save := TADOConnection.Create(nil);
        connect_save.ConnectionString := 'Persist Security Info=True;Provider=SQLOLEDB.1;User ID='+ sp_query_get.FieldByName('db_users_name').AsString + ';' +
                                         'Password='''+ PasswordFromCode(sp_query_get.FieldByName('db_password').AsAnsiString) + ''';' +
                                         'Initial Catalog='+ sp_query_get.FieldByName('db_name').AsString + ';' +
                                         'Data Source='+ sp_query_get.FieldByName('db_server').AsString +';';;
        connect_save.LoginPrompt      := False;
        connect_save.KeepConnection   := False;

        if res_get_etran then begin
//          sp_query_save := TADOQuery.Create(nil);
//          sp_query_save.Connection := connect_save;
          //sp_query_save.SQL.Add(GetProcedureFromRes('sp_query_save_new'));
//          sp_query_save.Parameters.ParamByName('query_id' ).Value := query_id;
//          sp_query_save.Parameters.ParamByName('query_xml').Value := send_xml;


          sp_query_save := TADOStoredProc.Create(nil);
          sp_query_save.Connection := connect_save;
          sp_query_save.ProcedureName := 'sp_query_save_new';
          sp_query_save.Parameters.Refresh;
          sp_query_save.Parameters.ParamByName('@query_id' ).Value := query_id;
          sp_query_save.Parameters.ParamByName('@query_xml').Value := send_xml;
          try
            sp_query_save.ExecProc;
            MonitorUpdate(RGB(229, 255, 232));
          except
            on E: Exception do begin
              Fstr_error_cod_result  := '3012';
              Fstr_error_result      := E.Message + #10 + send_xml;
              Fstr_error_name_result := 'Сохранение периода';
              MonitorError;
            end;
          end;
          sp_query_save.Free;

        end else begin
          sp_query_error := TADOStoredProc.Create(nil);
          sp_query_error.Connection := connect_save;
          sp_query_error.ProcedureName := 'sp_query_error';

          sp_query_error.Parameters.Refresh;
          sp_query_error.Parameters.ParamByName('@query_id'    ).Value := query_id;
          sp_query_error.Parameters.ParamByName('@set_server'  ).Value := False;
          sp_query_error.Parameters.ParamByName('@error_cod'   ).Value := Fstr_error_cod_result;
          sp_query_error.Parameters.ParamByName('@error_name'  ).Value := Fstr_error_name_result;
          sp_query_error.Parameters.ParamByName('@error_param' ).Value := Fstr_error_result;
          sp_query_error.ExecProc;

          sp_query_error.Free;
          MonitorError;
        end;

        connect_save.Free;

        sp_query_get.Next;
      end;

      res := True;

    except
      on E: Exception do begin
        Fstr_error_cod_result  := '300';
        Fstr_error_result      := E.Message;
        Fstr_error_name_result := 'Загрузка периодов';
        res := False;
        MonitorError;
      end;
    end;
  finally
    connect.Free;
    sp_query_get.Free;
  end;

  Result := res;
end;


function TThreadEtran2.LoadPeriodCheck(): boolean;
var       connect : TADOConnection;
     connect_save : TADOConnection;
     sp_query_get : TADOStoredProc;
    sp_query_save : TADOStoredProc;
   sp_query_error : TADOStoredProc;
              res : boolean;
    res_get_etran : boolean;
         send_xml : WideString;
         query_id : integer;
begin
  Fcnt_load_period := 0;
  try
    try
      MonitorInsert(RGB(255, 250, 229), 'Запрос списка периодов...', 'Загрузка периодов');

      connect := TADOConnection.Create(nil);
      connect.ConnectionString := Fconnect_str;
      connect.LoginPrompt    := False;
      connect.KeepConnection := False;

      sp_query_get := TADOStoredProc.Create(nil);
      sp_query_get.Connection := connect;
      sp_query_get.ProcedureName := 'sp_query_check_get';

      sp_query_get.Open;
      MonitorUpdate(RGB(229, 255, 232));
      Fcnt_load_period := sp_query_get.RecordCount;

      while not sp_query_get.Eof do begin

        Fstatus_str :=  'Загрузка периода: ' +
                        sp_query_get.FieldByName('users_group_name').AsString + ' ' +
                        sp_query_get.FieldByName('doc_type_name').AsString + ' период с ' +
                        FormatDateTime('dd.mm.yy hh:nn', sp_query_get.FieldByName('period_begin').AsDateTime) + ' по ' +
                        FormatDateTime('dd.mm.yy hh:nn', sp_query_get.FieldByName('period_end').AsDateTime) + #10 +
                        'Обработано периодов ' + IntToStr(sp_query_get.RecNo) + ' из ' + IntToStr(sp_query_get.RecordCount) + '...';
        Synchronize(SetStatus);


        MonitorInsert(RGB(255, 250, 229), 'Загрузка: ' +
        sp_query_get.FieldByName('users_group_name').AsString + ' ' +
        sp_query_get.FieldByName('doc_type_name').AsString + ' период с ' +
        FormatDateTime('dd.mm.yy hh:nn', sp_query_get.FieldByName('period_begin').AsDateTime) + ' по ' +
        FormatDateTime('dd.mm.yy hh:nn', sp_query_get.FieldByName('period_end').AsDateTime)
        , 'Загрузка периодов');


        query_id := sp_query_get.FieldByName('query_id').AsInteger;
        send_xml := sp_query_get.FieldByName('send_xml').AsString;


        // Получили список
        res_get_etran := GetEtran(sp_query_get.FieldByName('etran_ip').AsString,
                                  sp_query_get.FieldByName('etran_login').AsString,
                                  PasswordFromCode(sp_query_get.FieldByName('etran_password').AsAnsiString),
                                  send_xml);

        // Сохранили список
        connect_save := TADOConnection.Create(nil);
        connect_save.ConnectionString := 'Persist Security Info=True;Provider=SQLOLEDB.1;User ID='+ sp_query_get.FieldByName('db_users_name').AsString + ';' +
                                         'Password='''+ PasswordFromCode(sp_query_get.FieldByName('db_password').AsAnsiString) + ''';' +
                                         'Initial Catalog='+ sp_query_get.FieldByName('db_name').AsString + ';' +
                                         'Data Source='+ sp_query_get.FieldByName('db_server').AsString +';';;
        connect_save.LoginPrompt      := False;
        connect_save.KeepConnection   := False;

        if res_get_etran then begin
          sp_query_save := TADOStoredProc.Create(nil);
          sp_query_save.Connection := connect_save;
          sp_query_save.ProcedureName := 'sp_query_check_save_new';

          sp_query_save.Parameters.Refresh;
          sp_query_save.Parameters.ParamByName('@query_id' ).Value := query_id;
          sp_query_save.Parameters.ParamByName('@query_xml').Value := send_xml;
          try
            sp_query_save.ExecProc;
            MonitorUpdate(RGB(229, 255, 232));
          except
            on E: Exception do begin
              Fstr_error_cod_result  := '3015';
              Fstr_error_result      := E.Message;
              Fstr_error_name_result := 'Сохранение периода';
              MonitorError;
            end;
          end;
          sp_query_save.Free;

        end else begin
          sp_query_error := TADOStoredProc.Create(nil);
          sp_query_error.Connection := connect_save;
          sp_query_error.ProcedureName := 'sp_query_error';

          sp_query_error.Parameters.Refresh;
          sp_query_error.Parameters.ParamByName('@query_id'    ).Value := query_id;
          sp_query_error.Parameters.ParamByName('@set_server'  ).Value := False;
          sp_query_error.Parameters.ParamByName('@error_cod'   ).Value := Fstr_error_cod_result;
          sp_query_error.Parameters.ParamByName('@error_name'  ).Value := Fstr_error_name_result;
          sp_query_error.Parameters.ParamByName('@error_param' ).Value := Fstr_error_result;
          sp_query_error.ExecProc;

          sp_query_error.Free;
          MonitorError;
        end;

        connect_save.Free;

        sp_query_get.Next;
      end;

      res := True;

    except
      on E: Exception do begin
        Fstr_error_cod_result  := '300';
        Fstr_error_result      := E.Message;
        Fstr_error_name_result := 'Загрузка периодов';
        res := False;
        MonitorError;
      end;
    end;
  finally
    connect.Free;
    sp_query_get.Free;
  end;

  Result := res;
end;

function TThreadEtran2.LoadRun(): boolean;
var
       connect_etran : TADOConnection;
         connect_lis : TADOConnection;
             Q_etran : TADOQuery;
              Q_lis1 : TADOQuery;
                 res : boolean;
                  sp : TADOStoredProc;
sp_vagon_run_modify : TADOStoredProc;
      res_get_etran : boolean;
           send_xml, send_xml1 : WideString;
begin
  Fcnt_load_docs := 0;
  try
    try
      MonitorInsert(RGB(255, 250, 229), 'Загрузка НСИ вагонов (run)...', 'Загрузка НСИ вагонов (run)');

//      Synchronize(procedure begin
//        fmEtranMain.Memo1.Lines.Clear;
//        fmEtranMain.Memo1.Lines.Add('1...');
//      end);

      connect_etran := TADOConnection.Create(nil);
      connect_etran.ConnectionString := Fconnect_str;
      connect_etran.LoginPrompt    := False;
      connect_etran.KeepConnection := False;

      sp := TADOStoredProc.Create(nil);
      sp.Connection := connect_etran;
      sp.ProcedureName := 'sp_etran_inform_get';
      sp.Parameters.Refresh;
      sp.Parameters.ParamByName('@type_action').Value := 0;
      sp.Parameters.ParamByName('@inform_type').Value := 4;
      sp.Open;


      connect_lis := TADOConnection.Create(nil);
      connect_lis.ConnectionString := 'Persist Security Info=True;Provider=SQLOLEDB.1;User ID=sa;Password=14remTTetran;Initial Catalog=Lis1;Data Source=10.244.252.10;';
      connect_lis.LoginPrompt    := False;
      connect_lis.KeepConnection := False;

      Q_etran := TADOQuery.Create(nil);
      Q_etran.Connection := connect_etran;
      Q_etran.SQL.Add('SELECT top 1 * FROM view_connect WHERE set_load = 1 and read_doc_type_id = 2 ORDER BY connect_id');
      Q_etran.Open;

      sp_vagon_run_modify := TADOStoredProc.Create(nil);
      sp_vagon_run_modify.Connection := connect_lis;
      sp_vagon_run_modify.ProcedureName := 'sp_vagon_run_modify';

      Q_lis1 := TADOQuery.Create(nil);
      Q_lis1.Connection := connect_lis;

      if Q_etran.RecordCount > 0 then
        if sp.RecordCount > 0 then begin
//          Synchronize(procedure begin fmEtranMain.Memo1.Lines.Add('3...'); end);

          Q_lis1.SQL.Add('select top 300 num_vagon');
          Q_lis1.SQL.Add('FROM	FACT_TRACK_STAT t');
          Q_lis1.SQL.Add('      left join vagon_run on vagon_run.NOM_VAG = t.num_vagon');
          Q_lis1.SQL.Add('WHERE	t.set_archive IS NULL AND t.users_group_id = 158706 AND t.date_query BETWEEN DATEADD(month, -1, getdate()) AND getdate()+1');
          Q_lis1.SQL.Add('      and (vagon_run.date_load is null or datediff(dd, vagon_run.date_load, getdate())>1)');
          Q_lis1.SQL.Add('group by num_vagon');
          Q_lis1.Open;

          if Q_lis1.RecordCount > 0 then begin
//              Synchronize(procedure begin fmEtranMain.Memo1.Lines.Add('4...'); end);

              send_xml := '';
              send_xml := send_xml + '<GetInform>';
              send_xml := send_xml + '	<ns0:getReferenceSPV4725 xmlns:ns0="http://service.siw.pktbcki.rzd/">';
              send_xml := send_xml + '		<ns0:ReferenceSPV4725Request>';
              send_xml := send_xml + '			<idUser>0</idUser>';
              send_xml := send_xml + '			<vagons>';

              while not Q_lis1.Eof do begin
                send_xml := send_xml + '			  <vagon>' + Q_lis1.FieldByName('num_vagon').AsString + '</vagon>';
                Q_lis1.Next;
              end;

              send_xml := send_xml + '			</vagons>';
              send_xml := send_xml + '		</ns0:ReferenceSPV4725Request>';
              send_xml := send_xml + '	</ns0:getReferenceSPV4725>';
              send_xml := send_xml + '</GetInform>';

//              Synchronize(procedure begin fmEtranMain.Memo1.Lines.Add(send_xml); end);
              send_xml1 := send_xml;

              res_get_etran := GetEtran(Q_etran.FieldByName('etran_ip').AsString,
                                        Q_etran.FieldByName('etran_login').AsString,
                                        PasswordFromCode(Q_etran.FieldByName('etran_password').AsAnsiString),
                                        send_xml);

//              Synchronize(procedure begin fmEtranMain.Memo1.Lines.Add(Q_etran.FieldByName('etran_login').AsString); end);
//              Synchronize(procedure begin fmEtranMain.Memo1.Lines.Add(PasswordFromCode(Q_etran.FieldByName('etran_password').AsAnsiString)); end);

//              Synchronize(procedure begin fmEtranMain.Memo1.Lines.Add(send_xml); end);

              if res_get_etran then begin
                sp_vagon_run_modify.Close;
                sp_vagon_run_modify.Parameters.Refresh;
                sp_vagon_run_modify.Parameters.ParamByName('@vagon_xml' ).Value := send_xml;
                sp_vagon_run_modify.Parameters.ParamByName('@users_group_id').Value := -9;
                sp_vagon_run_modify.ExecProc;

                sp.Close;
                sp.Parameters.Refresh;
                sp.Parameters.ParamByName('@type_action'  ).Value := 1;
                sp.Parameters.ParamByName('@inform_type'  ).Value := 4;
                sp.Parameters.ParamByName('@inform_query' ).Value := send_xml1;
                sp.Parameters.ParamByName('@inform_answer').Value := send_xml;
                sp.ExecProc;

              end else begin
                sp.Close;
                sp.Parameters.Refresh;
                sp.Parameters.ParamByName('@type_action'  ).Value := 1;
                sp.Parameters.ParamByName('@inform_type'  ).Value := 4;
                sp.Parameters.ParamByName('@inform_query' ).Value := send_xml1;
                sp.Parameters.ParamByName('@inform_answer').Value := send_xml;
                sp.ExecProc;
              end;

          end;
        end;

    res := True;
    except
      on E: Exception do begin
        Fstr_error_cod_result  := '485';
        Fstr_error_result      := E.Message;
        Fstr_error_name_result := 'Сохранение НСИ (2) вагона';
        res := False;
        MonitorError;
      end;
    end;
  finally
    Q_lis1.Free;
    sp_vagon_run_modify.Free;
    connect_etran.Free;
    connect_lis.Free;
    sp.Free;
    Q_etran.Free;
  end;

  Result := res;

end;


function TThreadEtran2.LoadNSI(): boolean;
var
      connect_etran : TADOConnection;
        connect_lis : TADOConnection;
            Q_etran : TADOQuery;
             Q_lis1 : TADOQuery;
             Q_lis2 : TADOQuery;
                res : boolean;
sp_vagon_nsi_modify : TADOStoredProc;
      res_get_etran : boolean;
           send_xml : WideString;
begin
  Fcnt_load_docs := 0;
  try
    try
      MonitorInsert(RGB(255, 250, 229), 'Загрузка НСИ вагонов...', 'Загрузка НСИ вагонов');

      connect_etran := TADOConnection.Create(nil);
      connect_etran.ConnectionString := Fconnect_str;
      connect_etran.LoginPrompt    := False;
      connect_etran.KeepConnection := False;

      connect_lis := TADOConnection.Create(nil);
      connect_lis.ConnectionString := 'Persist Security Info=True;Provider=SQLOLEDB.1;User ID=sa;Password=14remTTetran;Initial Catalog=Lis1;Data Source=10.244.252.10;';
      connect_lis.LoginPrompt    := False;
      connect_lis.KeepConnection := False;

      Q_etran := TADOQuery.Create(nil);
      Q_etran.Connection := connect_etran;
      Q_etran.SQL.Add('SELECT top 1 * FROM view_connect WHERE set_load = 1 ORDER BY connect_id');
      Q_etran.Open;

      Q_lis2 := TADOQuery.Create(nil);
      Q_lis2.Connection := connect_lis;

      sp_vagon_nsi_modify := TADOStoredProc.Create(nil);
      sp_vagon_nsi_modify.Connection := connect_lis;
      sp_vagon_nsi_modify.ProcedureName := 'sp_vagon_nsi_modify';


      Q_lis1 := TADOQuery.Create(nil);
      Q_lis1.Connection := connect_lis;
      Q_lis1.SQL.Add('SELECT	DISTINCT users_group_id, date_load');
      Q_lis1.SQL.Add('FROM	lis1..vagon');
      Q_lis1.SQL.Add('      inner join lis1..global_id on vagon.vagon_id = global_id.global_id');
      Q_lis1.SQL.Add('      inner join lis1..users on global_id.users_owner = users.users_id');
      Q_lis1.SQL.Add('      left join  lis1..vagon_nsi on VAGON.vagon_id = vagon_nsi.vagon_id');
      Q_lis1.SQL.Add('WHERE	isnull(datediff(dd, vagon_nsi.date_load, getdate()), 5) >= 5');
      Q_lis1.SQL.Add('      and num_vagon in (SELECT num_vagon FROM FACT_TRACK_STAT WHERE set_archive IS NULL)');
      Q_lis1.SQL.Add('ORDER BY 1');
      Q_lis1.Open;
      while not Q_lis1.Eof do begin

        Q_lis2.SQL.Clear;
        Q_lis2.SQL.Add('SELECT	top 300 num_vagon');
        Q_lis2.SQL.Add('FROM	lis1..vagon');
        Q_lis2.SQL.Add('      inner join lis1..global_id on vagon.vagon_id = global_id.global_id');
        Q_lis2.SQL.Add('      inner join lis1..users on global_id.users_owner = users.users_id');
        Q_lis2.SQL.Add('      left join  lis1..vagon_nsi on VAGON.vagon_id = vagon_nsi.vagon_id');
        Q_lis2.SQL.Add('WHERE	isnull(datediff(dd, vagon_nsi.date_load, getdate()), 5) >= 5');
        Q_lis2.SQL.Add('      and num_vagon in (SELECT num_vagon FROM FACT_TRACK_STAT WHERE set_archive IS NULL)');
        Q_lis2.SQL.Add('ORDER BY 1');
        Q_lis2.Open;

        if Q_lis2.RecordCount > 0 then begin
          send_xml := '<getCarNSI version="1.0">';
          while not Q_lis2.Eof do begin

            send_xml := send_xml + '<car><carNumber value="' + Q_lis2.FieldByName('num_vagon').AsString + '"/></car>';

            Fcnt_load_docs := Fcnt_load_docs + 1;
            Q_lis2.Next;
          end;
          send_xml := send_xml + '<useLocalNsi/>';
          send_xml := send_xml + '<useMod11/>';
//          send_xml := send_xml + '<useOwnerHist/>';
          send_xml := send_xml + '</getCarNSI>';

          res_get_etran := GetEtran(Q_etran.FieldByName('etran_ip').AsString,
                                    Q_etran.FieldByName('etran_login').AsString,
                                    PasswordFromCode(Q_etran.FieldByName('etran_password').AsAnsiString),
                                    send_xml);


          if res_get_etran then begin
            sp_vagon_nsi_modify.Close;
            sp_vagon_nsi_modify.Parameters.Refresh;
            sp_vagon_nsi_modify.Parameters.ParamByName('@vagon_nsi_xml' ).Value := send_xml;
            sp_vagon_nsi_modify.Parameters.ParamByName('@users_group_id').Value := Q_lis1.FieldByName('users_group_id').AsInteger;
            sp_vagon_nsi_modify.ExecProc;
          end;

        end;


        Q_lis1.Next;
      end;

      res := True;
    except
      on E: Exception do begin
        Fstr_error_cod_result  := '485';
        Fstr_error_result      := E.Message;
        Fstr_error_name_result := 'Сохранение НСИ вагона';
        res := False;
        MonitorError;
      end;
    end;
  finally
    Q_lis1.Free;
    Q_lis2.Free;
    sp_vagon_nsi_modify.Free;
    connect_etran.Free;
    connect_lis.Free;
  end;

  Result := res;
end;


function TThreadEtran2.LoadFactTrack(): boolean;
var
      connect_etran : TADOConnection;
        connect_lis : TADOConnection;
            Q_etran : TADOQuery;
           Q_etran2 : TADOQuery;
             Q_lis1 : TADOQuery;
             Q_lis2 : TADOQuery;
                res : boolean;
sp_vagon_nsi_modify : TADOStoredProc;
      res_get_etran : boolean;
           send_xml : WideString;
           SP_fact_track_modify : TADOStoredProc;
           sp_vagon_modify : TADOStoredProc;
           sp_fact_track_STAT : TADOStoredProc;
           file_date : TDateTime;
           cnt : integer;
begin
  Fcnt_load_docs := 0;
  try
    try

      MonitorInsert(RGB(255, 250, 229), 'Загрузка Дислокации вагонов...', 'Загрузка Дислокации вагонов');

      connect_etran := TADOConnection.Create(nil);
      connect_etran.ConnectionString := Fconnect_str;
      connect_etran.LoginPrompt    := False;
      connect_etran.KeepConnection := False;

      connect_lis := TADOConnection.Create(nil);
      connect_lis.ConnectionString := 'Persist Security Info=True;Provider=SQLOLEDB.1;User ID=sa;Password=14remTTetran;Initial Catalog=Lis1;Data Source=10.244.252.10;';
      connect_lis.LoginPrompt    := False;
      connect_lis.KeepConnection := False;

      sp_vagon_nsi_modify := TADOStoredProc.Create(nil);
      sp_vagon_nsi_modify.Connection := connect_lis;
      sp_vagon_nsi_modify.ProcedureName := 'sp_vagon_nsi_modify';


      Q_etran2 := TADOQuery.Create(nil);
      Q_etran2.Connection := connect_etran;

      Q_etran := TADOQuery.Create(nil);
      Q_etran.Connection := connect_etran;
      Q_etran.SQL.Add('select invoice_id from ETRAN_TRANSFER_FACT where date_transfer is null');
      Q_etran.Open;

      Q_lis2 := TADOQuery.Create(nil);
      Q_lis2.Connection := connect_lis;

      Q_lis1 := TADOQuery.Create(nil);
      Q_lis1.Connection := connect_lis;

      cnt := 0;
      file_date := Now;
      while not Q_etran.Eof do begin

        Q_lis1.SQL.Clear;
        Q_lis1.SQL.Add('select');
        Q_lis1.SQL.Add('    fact_id, vagon_id, view_fact_all.num_vagon, num_document_full as doc_number, invCar.carTypeCode rod_vagon_cod, invCar.carTypeName rod_vagon_name, date_from_to date_otpr,');
        Q_lis1.SQL.Add('    road_begin_cod, road_begin_name, node_begin_cod, node_begin_name, datpr date_arrival, node_end_cod, node_end_name, invRecipTGNL grpol_tgnl, invRecipOKPO grpol_okpo,');
        Q_lis1.SQL.Add('    invRecipName grpol_name, invSenderTGNL grotpr_tgnl, invSenderOKPO grotpr_okpo, invSenderName grotpr_name, kargoETSNG_cod, kargoETSNG_name, kargoGNG_cod, kargoGNG_name, fact_weight,');
        Q_lis1.SQL.Add('    etran_date_expire date_norm_delivery, distance, view_vagon.model_name, invCar.carOwnerName OwnerOkpoName, invCar.carOwnerOKPO OwnerOkpo, road_begin_cod node_begin_road_cod,');
        Q_lis1.SQL.Add('    road_begin_name node_begin_road_name, road_end_cod node_end_road_cod, road_end_name node_end_road_name,');
        Q_lis1.SQL.Add('    case when node_end_cod is null then node_begin_cod else node_end_cod end node_operation_cod,');
        Q_lis1.SQL.Add('    case when node_end_cod is null then node_begin_name else node_end_name end node_operation_name,');
        Q_lis1.SQL.Add('    case when datpr is null then date_from_to else datpr end date_operation,');
        Q_lis1.SQL.Add('    case when node_end_cod is null then road_begin_cod else road_end_cod end road_operation_cod,');
        Q_lis1.SQL.Add('    case when node_end_cod is null then road_begin_name else road_end_name end road_operation_name,');
        Q_lis1.SQL.Add('    xml_reply_id');
        Q_lis1.SQL.Add('from	view_fact_all');
        Q_lis1.SQL.Add('      left join lis_etran..invoice on invoice.invoiceid = view_fact_all.xml_reply_id');
        Q_lis1.SQL.Add('      left join lis_etran..invCar on invoice.invoice_id = invCar.invoice_id and invCar.carNumber = view_fact_all.num_vagon');
        Q_lis1.SQL.Add('      left join view_vagon on view_fact_all.num_vagon = view_vagon.num_vagon');
        Q_lis1.SQL.Add('where	invoice.invoice_id = ' + Q_etran.FieldByName('invoice_id').AsString);
        Q_lis1.SQL.Add('order by 1 desc');
        Q_lis1.Open;


        while not Q_lis1.Eof do begin

          SP_fact_track_modify := TADOStoredProc.Create(nil);
          SP_fact_track_modify.Connection := connect_lis;
          SP_fact_track_modify.ProcedureName := 'SP_fact_track_modify';
          SP_fact_track_modify.Parameters.Refresh;
          SP_fact_track_modify.Parameters.ParamByName('@fact_track_id'       ).Value := -9;
          SP_fact_track_modify.Parameters.ParamByName('@type_action'         ).Value := 0;
          SP_fact_track_modify.Parameters.ParamByName('@format_file'         ).Value := 4;
          SP_fact_track_modify.Parameters.ParamByName('@date_query'          ).Value := file_date;
          SP_fact_track_modify.Parameters.ParamByName('@users_id'            ).Value := 3;
          SP_fact_track_modify.Parameters.ParamByName('@files_id'				     ).Value := null;
          SP_fact_track_modify.Parameters.ParamByName('@file_load_name'		   ).Value := 'этран';
          SP_fact_track_modify.Parameters.ParamByName('@file_load_date'		   ).Value := file_date;

          if Q_lis1.FieldByName('vagon_id').IsNull then begin
            sp_vagon_modify := TADOStoredProc.Create(nil);
            sp_vagon_modify.Connection := connect_lis;
            sp_vagon_modify.ProcedureName := 'sp_vagon_modify';
            sp_vagon_modify.Parameters.Refresh;
            sp_vagon_modify.Parameters.ParamByName('@type_action'          ).Value := 0;
            sp_vagon_modify.Parameters.ParamByName('@str_num_vagon'        ).Value := Q_lis1.FieldByName('num_vagon').Value;
            sp_vagon_modify.Parameters.ParamByName('@vagon_id'             ).Value := null;
            sp_vagon_modify.Parameters.ParamByName('@vagon_model_name'     ).Value := Q_lis1.FieldByName('model_name').Value;
            sp_vagon_modify.Parameters.ParamByName('@node_registration_id' ).Value := null;
            sp_vagon_modify.Parameters.ParamByName('@set_sanctions'        ).Value := False;

            sp_vagon_modify.Parameters.ParamByName('@owner_contract_id'   ).Value := 12065304;
            sp_vagon_modify.Parameters.ParamByName('@owner_date_begin'    ).Value := EncodeDate(2024, 1, 1);
            sp_vagon_modify.Parameters.ParamByName('@type_park_id'        ).Value := 4824867;

            sp_vagon_modify.ExecProc;
            SP_fact_track_modify.Parameters.ParamByName('@vagon_id').Value := sp_vagon_modify.Parameters.ParamByName('@vagon_id').Value;

            sp_vagon_modify.Free;

          end else begin
            SP_fact_track_modify.Parameters.ParamByName('@vagon_id').Value := Q_lis1.FieldByName('vagon_id').Value;
          end;

          SP_fact_track_modify.Parameters.ParamByName('@num_vagon'                ).Value := Q_lis1.FieldByName('num_vagon').Value;
          SP_fact_track_modify.Parameters.ParamByName('@doc_number'               ).Value := Q_lis1.FieldByName('doc_number').Value;
          SP_fact_track_modify.Parameters.ParamByName('@rod_vagon_cod'            ).Value := Q_lis1.FieldByName('rod_vagon_cod').Value;
          SP_fact_track_modify.Parameters.ParamByName('@rod_vagon_name'           ).Value := Q_lis1.FieldByName('rod_vagon_name').Value;
          SP_fact_track_modify.Parameters.ParamByName('@date_otpr'                ).Value := Q_lis1.FieldByName('date_otpr').Value;
          SP_fact_track_modify.Parameters.ParamByName('@road_begin_cod'           ).Value := Q_lis1.FieldByName('road_begin_cod').Value;
          SP_fact_track_modify.Parameters.ParamByName('@road_begin_name'          ).Value := Q_lis1.FieldByName('road_begin_name').Value;
          SP_fact_track_modify.Parameters.ParamByName('@node_begin_cod'           ).Value := Q_lis1.FieldByName('node_begin_cod').Value;
          SP_fact_track_modify.Parameters.ParamByName('@node_begin_name'          ).Value := Q_lis1.FieldByName('node_begin_name').Value;
          SP_fact_track_modify.Parameters.ParamByName('@date_arrival'             ).Value := Q_lis1.FieldByName('date_arrival').Value;
          SP_fact_track_modify.Parameters.ParamByName('@node_end_cod'             ).Value := Q_lis1.FieldByName('node_end_cod').Value;
          SP_fact_track_modify.Parameters.ParamByName('@node_end_name'            ).Value := Q_lis1.FieldByName('node_end_name').Value;
          SP_fact_track_modify.Parameters.ParamByName('@grpol_tgnl'               ).Value := Q_lis1.FieldByName('grpol_tgnl').Value;
          SP_fact_track_modify.Parameters.ParamByName('@grpol_okpo'               ).Value := Q_lis1.FieldByName('grpol_okpo').Value;
          SP_fact_track_modify.Parameters.ParamByName('@grpol_name'               ).Value := Q_lis1.FieldByName('grpol_name').Value;
          SP_fact_track_modify.Parameters.ParamByName('@grotpr_tgnl'              ).Value := Q_lis1.FieldByName('grotpr_tgnl').Value;
          SP_fact_track_modify.Parameters.ParamByName('@grotpr_okpo'              ).Value := Q_lis1.FieldByName('grotpr_okpo').Value;
          SP_fact_track_modify.Parameters.ParamByName('@grotpr_name'              ).Value := Q_lis1.FieldByName('grotpr_name').Value;
          SP_fact_track_modify.Parameters.ParamByName('@kargoETSNG_cod'           ).Value := Q_lis1.FieldByName('kargoETSNG_cod').Value;
          SP_fact_track_modify.Parameters.ParamByName('@kargoETSNG_name'          ).Value := Q_lis1.FieldByName('kargoETSNG_name').Value;
          SP_fact_track_modify.Parameters.ParamByName('@kargoGNG_cod'             ).Value := Q_lis1.FieldByName('kargoGNG_cod').Value;
          SP_fact_track_modify.Parameters.ParamByName('@kargoGNG_name'            ).Value := Q_lis1.FieldByName('kargoGNG_name').Value;
          SP_fact_track_modify.Parameters.ParamByName('@fact_weight'              ).Value := Q_lis1.FieldByName('fact_weight').Value;
          SP_fact_track_modify.Parameters.ParamByName('@date_operation'           ).Value := Q_lis1.FieldByName('date_operation').Value;
          SP_fact_track_modify.Parameters.ParamByName('@date_norm_delivery'       ).Value := Q_lis1.FieldByName('date_norm_delivery').Value;
          SP_fact_track_modify.Parameters.ParamByName('@distance'                 ).Value := Q_lis1.FieldByName('distance').Value;
          SP_fact_track_modify.Parameters.ParamByName('@model_name'               ).Value := Q_lis1.FieldByName('model_name').Value;
          SP_fact_track_modify.Parameters.ParamByName('@OwnerOkpoName'            ).Value := Q_lis1.FieldByName('OwnerOkpoName').Value;
          SP_fact_track_modify.Parameters.ParamByName('@OwnerOkpo'                ).Value := Q_lis1.FieldByName('OwnerOkpo').Value;
          SP_fact_track_modify.Parameters.ParamByName('@node_begin_road_cod'      ).Value := Q_lis1.FieldByName('node_begin_road_cod').Value;
          SP_fact_track_modify.Parameters.ParamByName('@node_begin_road_name'     ).Value := Q_lis1.FieldByName('node_begin_road_name').Value;
          SP_fact_track_modify.Parameters.ParamByName('@node_end_road_cod'        ).Value := Q_lis1.FieldByName('node_end_road_cod').Value;
          SP_fact_track_modify.Parameters.ParamByName('@node_end_road_name'       ).Value := Q_lis1.FieldByName('node_end_road_name').Value;
          SP_fact_track_modify.Parameters.ParamByName('@road_operation_cod'       ).Value := Q_lis1.FieldByName('road_operation_cod').Value;
          SP_fact_track_modify.Parameters.ParamByName('@road_operation_name'      ).Value := Q_lis1.FieldByName('road_operation_name').Value;
          SP_fact_track_modify.Parameters.ParamByName('@fact_track_trip_id'       ).Value := null;
          SP_fact_track_modify.ExecProc;
          SP_fact_track_modify.Free;

          inc(cnt);

          Q_lis1.Next;
        end;

        Q_etran2.SQL.Clear;
        Q_etran2.SQL.Add('update ETRAN_TRANSFER_FACT set date_transfer = getdate() where invoice_id = ' + Q_etran.FieldByName('invoice_id').AsString);
        Q_etran2.ExecSQL;

        Q_etran.Next;
      end;

      if cnt > 0 then begin
        sp_fact_track_STAT := TADOStoredProc.Create(nil);
        sp_fact_track_STAT.Connection := connect_lis;
        sp_fact_track_STAT.CommandTimeout := 600;
        sp_fact_track_STAT.ProcedureName := 'sp_fact_track_STAT';
        sp_fact_track_STAT.Parameters.Refresh;
        sp_fact_track_STAT.Parameters.ParamByName('@date_last').Value := Now;
        sp_fact_track_STAT.ExecProc;
      end;

      res := True;
    except
      on E: Exception do begin
        Fstr_error_cod_result  := '485';
        Fstr_error_result      := E.Message;
        Fstr_error_name_result := 'Сохранение НСИ вагона';
        res := False;
        MonitorError;
      end;
    end;
  finally
    Q_lis1.Free;
    Q_lis2.Free;
    Q_etran2.Free;
    connect_etran.Free;
    connect_lis.Free;
  end;

  Result := res;
end;

function TThreadEtran2.LoadDocument(): boolean;
 var         connect : TADOConnection;
       connect_save : TADOConnection;
  sp_query_docs_get : TADOStoredProc;
//  sp_query_docs_get : TADOQuery;
 sp_query_docs_save : TADOStoredProc;
     sp_query_error : TADOStoredProc;
                res : boolean;
      res_get_etran : boolean;
           send_xml : WideString;
           ss : string;
      query_docs_id : integer;
           dt_start : TDateTime;
   dt_etran, dt_sql : integer;
   vr : TStringStream;
   p : integer;
begin
  Fcnt_load_docs := 0;
  try
    try
      p := 0;
      MonitorInsert(RGB(255, 250, 229), 'Загрузка документов...', 'Загрузка документов');

      connect := TADOConnection.Create(nil);
      connect.ConnectionString := Fconnect_str;
      connect.LoginPrompt    := False;
      connect.KeepConnection := False;

      p := 1;
//      sp_query_docs_get := TADOQuery.Create(nil);
//      sp_query_docs_get.Connection := connect;
//      sp_query_docs_get.SQL.Add(GetProcedureFromRes('sp_query_docs_get'));
//      sp_query_docs_get.Open;

      sp_query_docs_get := TADOStoredProc.Create(nil);
      sp_query_docs_get.Connection := connect;
      sp_query_docs_get.ProcedureName := 'sp_query_docs_get';
      sp_query_docs_get.Parameters.Refresh;
      sp_query_docs_get.Open;

      p := 2;

      MonitorUpdate(RGB(229, 255, 232));
      Fcnt_load_docs := sp_query_docs_get.RecordCount;

      p := 3;

      while not sp_query_docs_get.Eof do begin

        LisSleep;
        Fstatus_str :=  'Загрузка документа: ' +
                        sp_query_docs_get.FieldByName('users_group_name').AsString + ' ' +
                        sp_query_docs_get.FieldByName('doc_type_name').AsString + ' ID ' + sp_query_docs_get.FieldByName('doc_id').AsString + #10 +
                        'Обработано документов ' + IntToStr(sp_query_docs_get.RecNo) + ' из ' + IntToStr(sp_query_docs_get.RecordCount) + '...';
        Synchronize(SetStatus);

        p := 4;

        MonitorInsert(RGB(255, 250, 229), 'Загрузка: ' +
        sp_query_docs_get.FieldByName('users_group_name').AsString + ' ' +
        sp_query_docs_get.FieldByName('doc_type_name').AsString + ' ID ' + sp_query_docs_get.FieldByName('doc_id').AsString
        , 'Загрузка документа');

        p := 5;

        query_docs_id := sp_query_docs_get.FieldByName('query_docs_id').AsInteger;
        send_xml      := sp_query_docs_get.FieldByName('send_xml').AsString;

        p := 6;

        // Получили список
        dt_start := Now;
        res_get_etran := GetEtran(sp_query_docs_get.FieldByName('etran_ip').AsString,
                                  sp_query_docs_get.FieldByName('etran_login').AsString,
                                  PasswordFromCode(sp_query_docs_get.FieldByName('etran_password').AsAnsiString),
                                  send_xml);
        dt_etran := MilliSecondsBetween(Now, dt_start);

        p := 7;

        // Сохранили список
        connect_save := TADOConnection.Create(nil);
        connect_save.ConnectionString := 'Persist Security Info=True;Provider=SQLOLEDB.1;User ID='+ sp_query_docs_get.FieldByName('db_users_name').AsString + ';' +
                                         'Password='''+ PasswordFromCode(sp_query_docs_get.FieldByName('db_password').AsAnsiString) + ''';' +
                                         'Initial Catalog='+ sp_query_docs_get.FieldByName('db_name').AsString + ';' +
                                         'Data Source='+ sp_query_docs_get.FieldByName('db_server').AsString +';';;
        connect_save.LoginPrompt      := False;
        connect_save.KeepConnection   := False;

        p := 8;

        if res_get_etran then begin
          sp_query_docs_save := TADOStoredProc.Create(nil);
          sp_query_docs_save.Connection := connect_save;
          sp_query_docs_save.ProcedureName := 'sp_query_docs_save';

          ss := ReplaceStr(send_xml, '<?xml version="1.0" encoding="utf-8"?>','');

          sp_query_docs_save.Parameters.Refresh;
          sp_query_docs_save.Parameters.ParamByName('@query_docs_id' ).Value := query_docs_id;
          sp_query_docs_save.Parameters.ParamByName('@doc_xml'       ).Value := ss;




          p := 9;
          try
            dt_start := Now;
            sp_query_docs_save.ExecProc;
            dt_sql := MilliSecondsBetween(Now, dt_start);
            MonitorUpdate(RGB(229, 255, 232), 'SOAP:' + IntToStr(dt_etran) + 'ms  SQL:' + IntToStr(dt_sql) + 'ms');

            p := 10;
          except
            on E: Exception do begin
              Fstr_error_cod_result  := '401';
              Fstr_error_result      := E.Message;
              Fstr_error_name_result := 'Сохранение документа:' + query_docs_id.ToString;
              MonitorError;

              vr := TStringStream.Create(send_xml);
              vr.SaveToFile('res' + query_docs_id.ToString + '.txt');
              vr.Free;
            end;
          end;
          sp_query_docs_save.Free;

          p := 11;
        end else begin
          sp_query_error := TADOStoredProc.Create(nil);
          sp_query_error.Connection := connect_save;
          sp_query_error.ProcedureName := 'sp_query_error';

          sp_query_error.Parameters.Refresh;
          sp_query_error.Parameters.ParamByName('@query_id'    ).Value := query_docs_id;
          sp_query_error.Parameters.ParamByName('@set_server'  ).Value := False;
          sp_query_error.Parameters.ParamByName('@error_cod'   ).Value := Fstr_error_cod_result;
          sp_query_error.Parameters.ParamByName('@error_name'  ).Value := Fstr_error_name_result;
          sp_query_error.Parameters.ParamByName('@error_param' ).Value := Fstr_error_result;
          sp_query_error.ExecProc;

          sp_query_error.Free;
          MonitorError;
        end;

        connect_save.Free;

        sp_query_docs_get.Next;
      end;

      res := True;

    except
      on E: Exception do begin
        Fstr_error_cod_result  := '400';
        Fstr_error_result      := E.Message + ':' + connect_save.ConnectionString;
        Fstr_error_name_result := 'Сохранение документа line = ' + p.ToString;
        res := False;
        MonitorError;
      end;
    end;
  finally
    connect.Free;
    sp_query_docs_get.Free;
  end;

  Result := res;
end;

function TThreadEtran2.RejectECP(): boolean;
var         connect : TADOConnection;
           send_xml : WideString;
sp_etran_ecp_modify : TADOStoredProc;
          Q, Q2, Q3 : TADOQuery;
                res : boolean;
begin
  res := True;
//  if (Ftime_send = 0) OR (MinutesBetween(now, Ftime_send) > 30) then begin
    try
      try
        MonitorInsert(RGB(255, 250, 229), 'Откат накладных...', 'Откат накладных');

        connect := TADOConnection.Create(nil);
        connect.ConnectionString := Fconnect_str;
        connect.LoginPrompt    := False;
        connect.KeepConnection := False;

        Q := TADOQuery.Create(nil);
        Q.Connection := connect;
        Q.SQL.Add('select etran_ecp_id, invoiceID from etran_ecp where invNeedForECP = 2 and date_send is not null and invoiceState = ''Заготовка'' and invoiceID is not null');
        Q.Open;

        Q3 := TADOQuery.Create(nil);
        Q3.Connection := connect;


        Q2 := TADOQuery.Create(nil);
        Q2.Connection := connect;
        Q2.SQL.Add('select top 1 etran_login, etran_password, etran_ip from etran_connect_new where set_load = 1');
        Q2.Open;



        MonitorUpdate(RGB(229, 255, 232));
        Fcnt_load_docs := Q.RecordCount;

        while not Q.Eof do begin

          Fstatus_str :=  'Откат накладных: ' + #10 +
                          'Обработано документов ' + IntToStr(Q.RecNo) + ' из ' + IntToStr(Q.RecordCount) + '...';
          Synchronize(SetStatus);
          MonitorInsert(RGB(255, 250, 229), 'Отправка:---', 'Отправка накладных');

          send_xml := '<getInvoice version="1.0"><invoiceID value="' + Q.FieldByName('invoiceID').AsString + '"/><useMod11/></getInvoice>';

          GetEtran(Q2.FieldByName('etran_ip').AsString,
                                  Q2.FieldByName('etran_login').AsString,
                                  PasswordFromCode(Q2.FieldByName('etran_password').AsAnsiString),
                                  send_xml);

          sp_etran_ecp_modify := TADOStoredProc.Create(nil);
          sp_etran_ecp_modify.Connection := connect;
          sp_etran_ecp_modify.ProcedureName := 'sp_etran_ecp_modify';
          sp_etran_ecp_modify.Parameters.Refresh;
          sp_etran_ecp_modify.Parameters.ParamByName('@etran_ecp_id'       ).Value := Q.FieldByName('etran_ecp_id').Value;
          sp_etran_ecp_modify.Parameters.ParamByName('@type_action'        ).Value := 204;
          sp_etran_ecp_modify.Parameters.ParamByName('@etran_ecp_reply_xml').Value := send_xml;
          sp_etran_ecp_modify.ExecProc;
          sp_etran_ecp_modify.Free;


          Q3.SQL.Clear;
          Q3.SQL.Add('select etran_ecp_id, invoiceID from etran_ecp where invNeedForECP = 2 and date_send is not null and invoiceState = ''Заготовка'' and invoiceID is not null and etran_ecp_id = ' + Q.FieldByName('etran_ecp_id').AsString);
          Q3.Open;
          if Q3.RecordCount > 0 then begin
            send_xml := '<rejectECP version="1.0"><docID value="' + Q.FieldByName('invoiceID').AsString + '"/><remark value=""/></rejectECP>';

            GetEtran(Q2.FieldByName('etran_ip').AsString,
                                    Q2.FieldByName('etran_login').AsString,
                                    PasswordFromCode(Q2.FieldByName('etran_password').AsAnsiString),
                                    send_xml);
          end;


          Q.Next;
        end;

        res := True;

      except
        on E: Exception do begin
          Fstr_error_cod_result  := '950';
          Fstr_error_result      := E.Message;
          Fstr_error_name_result := 'Сохранение документа';
          res := False;
          MonitorError;
        end;
      end;
    finally
      connect.Free;
      Q.Free;
      Q2.Free;
      Q3.Free;
    end;

//    Ftime_send := Now;
//  end;
  Result := res;
end;


function TThreadEtran2.SendInvoice(): boolean;
var         connect : TADOConnection;
           ECP, TSP : WideString;
         send_query : WideString;
sp_etran_ecp_modify : TADOStoredProc;
                  Q : TADOQuery;
                res : boolean;
begin
  res := True;
  if (Ftime_send = 0) OR (MinutesBetween(now, Ftime_send) > 30) then begin
    try
      try
        MonitorInsert(RGB(255, 250, 229), 'Отправка накладных...', 'Отправка накладных');

        connect := TADOConnection.Create(nil);
        connect.ConnectionString := Fconnect_str;
        connect.LoginPrompt    := False;
        connect.KeepConnection := False;

        Q := TADOQuery.Create(nil);
        Q.Connection := connect;
        Q.SQL.Add('SELECT etran_ecp_id, etran_ecp_xml, users_owner_id FROM etran_ecp inner join etran_global_id on etran_ecp.etran_ecp_id = etran_global_id.global_id WHERE date_send is null and set_automat = 1');
        Q.Open;

        MonitorUpdate(RGB(229, 255, 232));
        Fcnt_load_docs := Q.RecordCount;

        while not Q.Eof do begin

          Fstatus_str :=  'Отправка накладных: ' + #10 +
                          'Обработано документов ' + IntToStr(Q.RecNo) + ' из ' + IntToStr(Q.RecordCount) + '...';
          Synchronize(SetStatus);
          MonitorInsert(RGB(255, 250, 229), 'Отправка:---', 'Отправка накладных');

          send_query := Q.FieldByName('etran_ecp_xml').AsString;
//          GetIEtranSys(False,'http://10.248.35.14:8092/EtranServer/EtranLR.dll/soap').GetBlock('Ильюта', 'Fhn.if71', send_query, ECP, TSP);


          sp_etran_ecp_modify := TADOStoredProc.Create(nil);
          sp_etran_ecp_modify.Connection := connect;
          sp_etran_ecp_modify.ProcedureName := 'sp_etran_ecp_modify';
          sp_etran_ecp_modify.Parameters.Refresh;
          sp_etran_ecp_modify.Parameters.ParamByName('@etran_ecp_id').Value := Q.FieldByName('etran_ecp_id').Value;
          sp_etran_ecp_modify.Parameters.ParamByName('@type_action' ).Value := 3;
          sp_etran_ecp_modify.Parameters.ParamByName('@date_send'   ).Value := Now;
          sp_etran_ecp_modify.Parameters.ParamByName('@etran_ecp_reply_xml').Value := send_query;
          sp_etran_ecp_modify.Parameters.ParamByName('@FIO_users_send'     ).Value := 'AUTO:LIS-ETRAN';
          sp_etran_ecp_modify.ExecProc;

          Q.Next;
        end;

        res := True;

      except
        on E: Exception do begin
          Fstr_error_cod_result  := '950';
          Fstr_error_result      := E.Message;
          Fstr_error_name_result := 'Сохранение документа';
          res := False;
          MonitorError;
        end;
      end;
    finally
      connect.Free;
      Q.Free;
    end;

    Ftime_send := Now;
  end;
  Result := res;
end;



procedure TThreadEtran2.SetStatus;
begin
  fmEtranMain.Label2.Caption := Fstatus_str;
end;

procedure TThreadEtran2.SetMonitorCLEAR;
begin
  fmEtranMain.ClientDS_Monitor.EmptyDataSet;
end;

procedure TThreadEtran2.SetMonitorPRINT;
begin
  fmEtranMain.ClientDS_Monitor.Append;
  fmEtranMain.ClientDS_Monitor.FieldByName('color'              ).Value := clWhite;
  fmEtranMain.ClientDS_Monitor.FieldByName('monitor_date_begin' ).Value := Now;
  fmEtranMain.ClientDS_Monitor.FieldByName('monitor_date_end'   ).Value := Now;
  fmEtranMain.ClientDS_Monitor.FieldByName('monitor_text'       ).Value := Fstatus_str;
  fmEtranMain.ClientDS_Monitor.FieldByName('monitor_status'     ).Value := '';
  fmEtranMain.ClientDS_Monitor.FieldByName('monitor_type'       ).Value := '';
  fmEtranMain.ClientDS_Monitor.FieldByName('monitor_font_bold'  ).Value := True;
  fmEtranMain.ClientDS_Monitor.Post;
  Fmonitor_id := fmEtranMain.ClientDS_Monitor.FieldByName('monitor_id').Value;
end;

procedure TThreadEtran2.SetMonitorINSERT;
begin
  fmEtranMain.ClientDS_Monitor.Append;
  fmEtranMain.ClientDS_Monitor.FieldByName('color'              ).Value := Fmonitor_color;
  fmEtranMain.ClientDS_Monitor.FieldByName('monitor_date_begin' ).Value := Fmonitor_date_begin;
  fmEtranMain.ClientDS_Monitor.FieldByName('monitor_date_end'   ).Value := null;
  fmEtranMain.ClientDS_Monitor.FieldByName('monitor_text'       ).Value := Fmonitor_text;
  fmEtranMain.ClientDS_Monitor.FieldByName('monitor_status'     ).Value := Fmonitor_status;
  fmEtranMain.ClientDS_Monitor.FieldByName('monitor_type'       ).Value := Fmonitor_type;
  fmEtranMain.ClientDS_Monitor.Post;
  Fmonitor_id := fmEtranMain.ClientDS_Monitor.FieldByName('monitor_id').Value;
end;

procedure TThreadEtran2.SetMonitorUPDATE;
begin
  fmEtranMain.ClientDS_Monitor.Locate('monitor_id', Fmonitor_id, []);
  fmEtranMain.ClientDS_Monitor.Edit;
  fmEtranMain.ClientDS_Monitor.FieldByName('color'              ).Value := Fmonitor_color;
  fmEtranMain.ClientDS_Monitor.FieldByName('monitor_date_end'   ).Value := Fmonitor_date_end;
  fmEtranMain.ClientDS_Monitor.FieldByName('monitor_status'     ).Value := Fmonitor_status;
  if Fmonitor_text <> '' then begin
    fmEtranMain.ClientDS_Monitor.FieldByName('monitor_text'       ).Value := Fmonitor_text;
  end;
  fmEtranMain.ClientDS_Monitor.Post;
end;

procedure TThreadEtran2.SetError;
begin
  //if Fstr_error_cod_result <> '' then begin
    fmEtranMain.ClientDS_Error.Append;
    fmEtranMain.ClientDS_Error.FieldByName('error_date'    ).Value := Now;
    fmEtranMain.ClientDS_Error.FieldByName('error_cod'     ).Value := Fstr_error_cod_result;
    fmEtranMain.ClientDS_Error.FieldByName('error_message' ).Value := Fstr_error_result;
    fmEtranMain.ClientDS_Error.FieldByName('error_name'    ).Value := Fstr_error_name_result;
    fmEtranMain.ClientDS_Error.Post;
//  end;
  Fstr_error_cod_result   := '';
  Fstr_error_result       := '';
  Fstr_error_name_result  := '';
end;

procedure TThreadEtran2.MonitorInsert(color: integer; text: string; monitor_type: string);
begin
  Fmonitor_color      := color;
  Fmonitor_date_begin := Now;
  Fmonitor_date_end   := 0;
  Fmonitor_text       := text;
  Fmonitor_status     := 'Выполняется';
  Fmonitor_type       := monitor_type;
  Synchronize(SetMonitorINSERT);
end;

procedure TThreadEtran2.MonitorClear();
begin
  Synchronize(SetMonitorCLEAR);
end;

procedure TThreadEtran2.MonitorUpdate(color: integer; text: string = '');
var cl : TColor;
begin
  // RGB(229, 255, 232) - green
  // RGB(255, 250, 229) - yellow
  // RGB(255, 229, 229) - red
  // RGB(229, 233, 255) - blue
  Fmonitor_color      := color; //RGB(229, 233, 255);
  Fmonitor_date_end   := Now;
  Fmonitor_status     := 'Завершено';
  if text <> '' then Fmonitor_text := text;
  Synchronize(SetMonitorUPDATE);
end;

procedure TThreadEtran2.MonitorError();
begin
  Fmonitor_color      := RGB(255, 229, 229);
  Fmonitor_date_end   := Now;
  Fmonitor_status     := 'Ошибка';
  Synchronize(SetMonitorUPDATE);
  Synchronize(SetError);
end;


function  TThreadEtran2.GetProcedureFromRes(procedure_name: string): string;
var
  ResStream: TResourceStream;
  StrStream: TStringStream;
  procedure_body : string;
begin
  Synchronize(
    procedure begin
      ResStream := TResourceStream.Create(HInstance, procedure_name, RT_RCDATA);
      StrStream := TStringStream.Create();

      StrStream.LoadFromStream(ResStream);
      procedure_body := StrStream.DataString;

      StrStream.Free;
      ResStream.Free;
    end);

  Result := procedure_body;
end;




end.
