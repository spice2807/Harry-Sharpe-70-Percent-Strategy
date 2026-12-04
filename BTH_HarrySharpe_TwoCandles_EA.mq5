//+------------------------------------------------------------------+
//| BTH_HarrySharpe_TwoCandles_EA.mq5                                 |
//| Backtest the Hype - Harry Sharpe "70% win rate" strategy, coded   |
//| https://backtestthehype.com                                       |
//|                                                                   |
//| Version 1 = SLOW: the IQCapital interview, word for word          |
//|   (Nasdaq, 15 min, New York open, both candles must agree,        |
//|    strong breakout candle, spring entry, 1:1).                    |
//| Version 2 = FAST: the "any beginner" version from his guide       |
//|   (London + New York, mixed bias = both ways, any small range,    |
//|    weaker breakout allowed, plus his pullback setup, 1:1).        |
//|                                                                   |
//| The strategy idea belongs to Harry Sharpe. The code and the exact |
//| definitions ("our calls") are by Backtest the Hype. Education     |
//| only, not financial advice.                                       |
//+------------------------------------------------------------------+
#property copyright "Backtest the Hype"
#property link      "https://backtestthehype.com"
#property version   "1.00"
#property strict

#include <Trade/Trade.mqh>

input int    InpVersion        = 1;      // TEST VERSION: 1 = Slow (interview), 2 = Fast (any beginner)
input double InpRiskPercent    = 1.0;    // Risk per trade, % of balance
input int    InpServerMinusNY  = 7;      // Broker server time minus New York time, hours (most brokers: 7)
input ENUM_TIMEFRAMES InpTF    = PERIOD_M15; // Signal timeframe (he uses 15 min, sometimes 5 min)
input long   InpMagic          = 26120401;   // Magic number

CTrade trade;

//--- pending-setup state
int      g_stage   = 0;      // 0 none, 1 wait top-wick candle, 2 wait dip, 3 order live
int      g_dir     = 0;      // +1 long, -1 short
double   g_bLow    = 0, g_bHigh = 0, g_level = 0, g_hh = 0, g_ll = 0, g_stop = 0;
int      g_count   = 0;      // candles counted in the current stage
int      g_live    = 0;      // candles an order may stay live
ulong    g_order   = 0;
datetime g_lastBar = 0;
int      g_dayKey  = -1, g_sesKey = -1, g_tradesDay = 0, g_tradesSes = 0;
ulong    g_lastPos = 0;

//+------------------------------------------------------------------+
int OnInit()
  {
   trade.SetExpertMagicNumber(InpMagic);
   if(InpVersion!=1 && InpVersion!=2) { Print("InpVersion must be 1 or 2"); return INIT_PARAMETERS_INCORRECT; }
   return INIT_SUCCEEDED;
  }

//--- New York clock helpers ------------------------------------------
datetime ToNY(datetime server) { return server - InpServerMinusNY*3600; }
int NYMin(datetime server) { MqlDateTime d; TimeToStruct(ToNY(server),d); return d.hour*60+d.min; }
int NYDay(datetime server) { MqlDateTime d; TimeToStruct(ToNY(server),d); return d.year*1000+d.day_of_year; }
int NYDow(datetime server) { MqlDateTime d; TimeToStruct(ToNY(server),d); return d.day_of_week; }
datetime NYMidnightServer(datetime server)
  {
   datetime ny=ToNY(server); MqlDateTime d; TimeToStruct(ny,d); d.hour=0; d.min=0; d.sec=0;
   return StructToTime(d) + InpServerMinusNY*3600;
  }

//--- session windows (NY minutes): signal from/to, order expiry, flat time, 4H candle start
struct Session { int sigLo, sigHi, expire, flat, h4Start; };
bool GetSession(int nyMin, Session &s, int &id)
  {
   if(InpVersion==1)
     { s.sigLo=570; s.sigHi=660; s.expire=720; s.flat=960; s.h4Start=300; id=1;   // 09:30-11:00, expire 12:00, flat 16:00, 4H 05:00-09:00
       return (nyMin>=s.sigLo-60 && nyMin<s.flat); }
   // Fast: London + New York
   if(nyMin>=60 && nyMin<480)  { s.sigLo=120; s.sigHi=300; s.expire=330; s.flat=480; s.h4Start=-180; id=1; return true; } // London 02:00-05:00, 4H 21:00-01:00
   if(nyMin>=540 && nyMin<960) { s.sigLo=570; s.sigHi=720; s.expire=750; s.flat=960; s.h4Start=300;  id=2; return true; } // NY 09:30-12:00, 4H 05:00-09:00
   return false;
  }

int Colour(ENUM_TIMEFRAMES tf, int shift)
  {
   double o=iOpen(_Symbol,tf,shift), c=iClose(_Symbol,tf,shift);
   if(o==0 || c==0) return 0;
   return (c>o) ? 1 : (c<o ? -1 : 0);
  }

//--- the two candles: previous daily candle + last closed 4H candle before the session
//    returns +1 longs only, -1 shorts only, 0 = disagree (Slow: no trade, Fast: both ways)
int Bias(datetime barTime, const Session &s)
  {
   int dshift=iBarShift(_Symbol,PERIOD_D1,barTime,false);
   int daily=Colour(PERIOD_D1,dshift+1);
   datetime h4t=NYMidnightServer(barTime)+s.h4Start*60;
   int hshift=iBarShift(_Symbol,PERIOD_H4,h4t,true);
   if(hshift<0) return 0;
   int h4=Colour(PERIOD_H4,hshift);
   if(daily==1 && h4==1)   return 1;
   if(daily==-1 && h4==-1) return -1;
   return 0;
  }

double ADR14(datetime barTime)
  {
   int sh=iBarShift(_Symbol,PERIOD_D1,barTime,false);
   double sum=0; int n=0;
   for(int i=sh+1;i<=sh+14;i++){ double h=iHigh(_Symbol,PERIOD_D1,i), l=iLow(_Symbol,PERIOD_D1,i); if(h>0){ sum+=h-l; n++; } }
   return n>0 ? sum/n : 0;
  }

double Lots(double entry,double stop)
  {
   double dist=MathAbs(entry-stop); if(dist<=0) return 0;
   double tv=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE), ts=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(tv<=0 || ts<=0) return 0;
   double risk=AccountInfoDouble(ACCOUNT_BALANCE)*InpRiskPercent/100.0;
   double lots=risk/(dist/ts*tv);
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP), mn=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN), mx=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   lots=MathFloor(lots/step)*step;
   return MathMax(mn,MathMin(mx,lots));
  }

bool HasPosition()
  {
   for(int i=PositionsTotal()-1;i>=0;i--){ ulong t=PositionGetTicket(i); if(PositionGetString(POSITION_SYMBOL)==_Symbol && PositionGetInteger(POSITION_MAGIC)==InpMagic) return true; }
   return false;
  }
bool OrderAlive(ulong t){ return t>0 && OrderSelect(t); }
void CancelOrder(){ if(OrderAlive(g_order)) trade.OrderDelete(g_order); g_order=0; g_stage=0; }
void CloseAll()
  {
   for(int i=PositionsTotal()-1;i>=0;i--){ ulong t=PositionGetTicket(i); if(PositionGetString(POSITION_SYMBOL)==_Symbol && PositionGetInteger(POSITION_MAGIC)==InpMagic) trade.PositionClose(t); }
   CancelOrder();
  }

//--- place the stop order: 1:1 target, stop floor = 5% of the 14-day average daily range
bool PlaceStop(int dir,double entry,double stop,datetime barTime)
  {
   double adr=ADR14(barTime), floorDist=0.05*adr;
   if(dir>0 && entry-stop<floorDist) stop=entry-floorDist;
   if(dir<0 && stop-entry<floorDist) stop=entry+floorDist;
   double r=MathAbs(entry-stop); if(r<=0) return false;
   double tp=dir>0 ? entry+r : entry-r;
   int dg=(int)SymbolInfoInteger(_Symbol,SYMBOL_DIGITS);
   entry=NormalizeDouble(entry,dg); stop=NormalizeDouble(stop,dg); tp=NormalizeDouble(tp,dg);
   double lots=Lots(entry,stop); if(lots<=0) return false;
   bool ok=dir>0 ? trade.BuyStop(lots,entry,_Symbol,stop,tp) : trade.SellStop(lots,entry,_Symbol,stop,tp);
   if(ok){ g_order=trade.ResultOrder(); g_stage=3; g_count=0; }
   return ok;
  }

//+------------------------------------------------------------------+
//| SLOW (Version 1) - interview rules                                |
//+------------------------------------------------------------------+
// latest run of 2+ candles against the bias inside the 8 candles before the breakout, level on bodies
bool SlowLevel(const MqlRates &r[],int dir,double &level)
  {
   int k=2;
   while(k<=9)
     {
      bool against = dir>0 ? r[k].close<r[k].open : r[k].close>r[k].open;
      if(!against){ k++; continue; }
      int j=k; double lv = dir>0 ? r[k].open : r[k].open;
      while(j<=9 && (dir>0 ? r[j].close<r[j].open : r[j].close>r[j].open))
        { lv = dir>0 ? MathMax(lv,r[j].open) : MathMin(lv,r[j].open); j++; }
      if(j-k>=2){ level=lv; return true; }
      k=j;
     }
   return false;
  }

void SlowOnBar(const MqlRates &r[],const Session &s)
  {
   datetime closeT=r[1].time+PeriodSeconds(InpTF);
   int m=NYMin(closeT);
   double o=r[1].open,c=r[1].close,h=r[1].high,l=r[1].low,rng=h-l;

   if(g_stage==3) // order live: 4 candles after the dip, cancel if a candle closes beyond the breakout candle
     {
      g_count++;
      if(!OrderAlive(g_order)){ g_order=0; g_stage=0; return; }
      bool broke = g_dir>0 ? c<g_bLow : c>g_bHigh;
      if(broke || g_count>=4 || m>=s.expire) CancelOrder();
      return;
     }
   if(g_stage==1) // the candle after the breakout must have a top wick (bottom wick for shorts)
     {
      bool wick = g_dir>0 ? h>MathMax(o,c) : l<MathMin(o,c);
      if(!wick){ g_stage=0; return; }
      g_stage=2; g_count=0;
     }
   if(g_stage==2) // dip: first of the next 3 candles (C1 included) that takes the previous low, with a bottom wick
     {
      g_count++;
      g_hh=MathMax(g_hh,h); g_ll=MathMin(g_ll,l);
      if(g_dir>0 ? c<g_bLow : c>g_bHigh){ g_stage=0; return; }
      bool dip = g_dir>0 ? (l<r[2].low && MathMin(o,c)>l) : (h>r[2].high && MathMax(o,c)<h);
      if(dip)
        {
         if(m<s.expire) PlaceStop(g_dir, g_dir>0 ? g_hh : g_ll, g_dir>0 ? g_bLow : g_bHigh, r[1].time);
         if(g_stage!=3) g_stage=0;
         return;
        }
      if(g_count>=3) g_stage=0;
      return;
     }

   // stage 0: look for a breakout
   if(m<s.sigLo || m>s.sigHi || g_tradesDay>=2 || HasPosition()) return;
   int bias=Bias(r[1].time,s); if(bias==0) return;
   double level;
   if(!SlowLevel(r,bias,level)) return;
   bool strong = rng>0 && MathAbs(c-o)>=0.5*rng;
   bool brk = bias>0 ? (c>o && c>level && r[2].close<=level) : (c<o && c<level && r[2].close>=level);
   if(!(brk && strong)) return;
   g_dir=bias; g_bLow=l; g_bHigh=h; g_hh=h; g_ll=l; g_stage=1; g_count=0;
  }

//+------------------------------------------------------------------+
//| FAST (Version 2) - "any beginner" rules                           |
//+------------------------------------------------------------------+
bool FastSetup1(const MqlRates &r[],int dir,double &entry,double &stop,double &level)
  {
   double o=r[1].open,c=r[1].close,h=r[1].high,l=r[1].low,rng=h-l;
   // level = the most recent with-trend-then-against pair in the last 24 candles, on bodies
   bool found=false;
   for(int k=2;k<=24;k++)
     {
      bool newer = dir>0 ? r[k].close<r[k].open   : r[k].close>r[k].open;
      bool older = dir>0 ? r[k+1].close>r[k+1].open : r[k+1].close<r[k+1].open;
      if(newer && older)
        { level = dir>0 ? MathMax(MathMax(r[k].open,r[k].close),MathMax(r[k+1].open,r[k+1].close))
                        : MathMin(MathMin(r[k].open,r[k].close),MathMin(r[k+1].open,r[k+1].close));
          found=true; break; }
     }
   if(!found) return false;
   bool brk = dir>0 ? (c>o && c>level && r[2].close<=level) : (c<o && c<level && r[2].close>=level);
   if(!brk || rng<=0 || MathAbs(c-o)<0.3*rng) return false;
   bool liq=false; // liquidity: any of the last 6 candles (breakout included) took the previous candle's low/high
   for(int k=1;k<=6;k++) if(dir>0 ? r[k].low<r[k+1].low : r[k].high>r[k+1].high){ liq=true; break; }
   if(!liq) return false;
   entry = dir>0 ? h : l; stop = dir>0 ? l : h;
   return true;
  }

bool FastSetup2(const MqlRates &r[],int dir,double &entry,double &stop)
  {
   double o=r[1].open,c=r[1].close;
   if(dir>0 ? !(c>o) : !(c<o)) return false;
   int n=0; // 1-4 pullback candles
   while(n<4 && (dir>0 ? r[2+n].close<r[2+n].open : r[2+n].close>r[2+n].open)) n++;
   if(n<1) return false;
   int p=2+n; // the push candle made the highest high (lowest low) of the last 6 candles
   for(int k=p;k<p+6;k++) if(dir>0 ? r[k].high>r[p].high : r[k].low<r[p].low) return false;
   entry = dir>0 ? r[1].high : r[1].low; stop = dir>0 ? r[1].low : r[1].high;
   return true;
  }

void FastOnBar(const MqlRates &r[],const Session &s)
  {
   datetime closeT=r[1].time+PeriodSeconds(InpTF);
   int m=NYMin(closeT);
   double c=r[1].close;
   if(g_stage==3)
     {
      g_count++;
      if(!OrderAlive(g_order)){ g_order=0; g_stage=0; return; }
      bool back = g_level!=0 && (g_dir>0 ? c<g_level : c>g_level);
      if(back || g_count>=3 || m>=s.expire) CancelOrder();
      return;
     }
   if(m<s.sigLo || m>s.sigHi || g_tradesSes>=2 || HasPosition()) return;
   int bias=Bias(r[1].time,s);
   for(int pass=0;pass<2;pass++)
     {
      int dir = pass==0 ? 1 : -1;
      if(bias!=0 && dir!=bias) continue;   // agree = one way only, disagree = both ways
      double e,st,lv;
      if(FastSetup1(r,dir,e,st,lv)){ g_dir=dir; g_level=lv; if(PlaceStop(dir,e,st,r[1].time)) return; }
      if(FastSetup2(r,dir,e,st))   { g_dir=dir; g_level=0;  if(PlaceStop(dir,e,st,r[1].time)) return; }
     }
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   datetime now=TimeCurrent();
   int m=NYMin(now), dow=NYDow(now);
   Session s; int sid=0;
   bool inSes=GetSession(m,s,sid);

   // count new fills
   for(int i=PositionsTotal()-1;i>=0;i--)
     {
      ulong t=PositionGetTicket(i);
      if(PositionGetString(POSITION_SYMBOL)==_Symbol && PositionGetInteger(POSITION_MAGIC)==InpMagic && t!=g_lastPos)
        { g_lastPos=t; g_tradesDay++; g_tradesSes++; g_order=0; g_stage=0; }
     }
   // reset counters per NY day / session
   int dk=NYDay(now); if(dk!=g_dayKey){ g_dayKey=dk; g_tradesDay=0; }
   int sk=dk*10+sid;  if(sk!=g_sesKey){ g_sesKey=sk; g_tradesSes=0; }

   // flat time: everything closed, every order gone
   bool flat = !inSes || dow==0 || dow==6;
   if(inSes && m>=s.flat) flat=true;
   if(flat){ if(HasPosition() || OrderAlive(g_order)) CloseAll(); g_stage=0; return; }

   datetime bt=iTime(_Symbol,InpTF,0);
   if(bt==g_lastBar) return;
   g_lastBar=bt;

   MqlRates r[]; ArraySetAsSeries(r,true);
   if(CopyRates(_Symbol,InpTF,0,40,r)<40) return;

   if(InpVersion==1) SlowOnBar(r,s); else FastOnBar(r,s);
  }
//+------------------------------------------------------------------+
