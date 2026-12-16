import unittest,time
from datetime import datetime as D
from cron import next_run as n
A=D(2026,1,15,10,30,20,5) # Thursday
class T(unittest.TestCase):
    def q(s,e,w,a=A): s.assertEqual(n(e,a),w,e)
    def test_every(s): s.q("* * * * *",D(2026,1,15,10,31))
    def test_strict(s): s.q("30 10 * * *",D(2026,1,16,10,30),D(2026,1,15,10,30)); s.q("30 10 * * *",D(2026,1,16,10,30))
    def test_step(s): s.q("*/20 * * * *",D(2026,1,15,10,40)); s.q("5/20 * * * *",D(2026,1,15,10,45)); s.q("10-30/7 * * * *",D(2026,1,15,11,10))
    def test_list(s): s.q("0 8,12-14/2,23 * * *",D(2026,1,15,12,0)); s.q("0  9   * * *",D(2026,1,16,9,0))
    def test_sunday(s): s.q("0 0 * * 0",D(2026,1,18)); s.q("0 0 * * 7",D(2026,1,18)); s.q("0 0 * * 5-7",D(2026,1,16)); s.q("0 0 * * 6-7",D(2026,1,18),D(2026,1,17,5))
    def test_names(s): s.q("0 0 1 mar *",D(2026,3,1)); s.q("0 0 * * Mon-FRI",D(2026,1,19),D(2026,1,16,3)); s.q("0 0 1 feb,JUN *",D(2026,6,1),D(2026,2,1))
    def test_or(s): s.q("0 0 20 * MON",D(2026,1,19)); s.q("0 0 17 * MON",D(2026,1,17))
    def test_and_when_star(s): s.q("0 0 */10 * MON",D(2026,5,11)); s.q("0 0 13 * *",D(2026,2,13))
    def test_month_end(s): s.q("0 0 31 * *",D(2026,3,31),D(2026,1,31)); s.q("59 23 31 12 *",D(2026,12,31,23,59)); s.q("* * * * *",D(2027,1,1),D(2026,12,31,23,59,59))
    def test_leap(s):
        t=time.time(); s.q("0 0 29 2 *",D(2028,2,29)); s.q("0 0 29 2 *",D(2104,2,29),D(2096,2,29)); s.q("0 0 29 2 */7",D(2032,2,29)); s.assertLess(time.time()-t,3)
    def test_never(s):
        t=time.time()
        for e in("0 0 31 2 *","0 0 30 feb *","0 0 31 4,6,9,11 *"):
            with s.assertRaises(ValueError,msg=e): n(e,A)
        s.assertLess(time.time()-t,3)
    def test_or_rescues_never(s): s.q("0 0 31 2 MON",D(2026,2,2))
    def test_bad(s):
        for e in("","* * * *","* * * * * *","60 * * * *","* 24 * * *","* * 0 * *","* * 32 * *","* * * 13 *","* * * 0 *","* * * * 8","5-1 * * * *","*/0 * * * *","a * * * *","1,,2 * * * *","1- * * * *","-5 * * * *","*/ * * * *","* * * foo *","JAN * * * *","1/2/3 * * * *"):
            with s.assertRaises(ValueError,msg=e): n(e,A)
