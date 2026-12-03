package com.huijizhang.huiwanji
import org.junit.Assert.*
import org.junit.Test
class CaptureCoordinatorTest {
 private fun c(id:String,ch:String,pkg:String="wechat",amount:Double=10.0,type:Int?=0,at:Long=1000)=CaptureCandidate(id,ch,pkg,amount,type,at)
 @Test fun `通知先到等待主渠道并只展示一次`() { val x=CaptureCoordinator();val e=x.submit(c("n","notif"),1000,true);assertTrue(x.ready(2000).isEmpty());assertEquals(e.id,x.submit(c("a","a11y"),2100,true).id);assertEquals("a",x.ready(2100).single().selected!!.token);assertTrue(x.ready(5000).isEmpty()) }
 @Test fun `主渠道不可用通知立即兜底`() { val x=CaptureCoordinator();x.submit(c("n","notif"),1000,false);assertEquals(1,x.ready(1000).size) }
 @Test fun `通知超时兜底且迟到主渠道不重建弹窗`() { val x=CaptureCoordinator();val e=x.submit(c("n","notif"),1000,true);assertEquals(1,x.ready(2800).size);x.submit(c("a","a11y"),3000,true);assertTrue(x.ready(3000).isEmpty());assertEquals("a",x.best(e)!!.token) }
 @Test fun `平台方向金额不同不能合并`() { val x=CaptureCoordinator();val e=x.submit(c("n","notif"),1000,true);assertNotEquals(e.id,x.submit(c("a","a11y",amount=20.0),1001,true).id);assertNotEquals(e.id,x.submit(c("b","a11y",pkg="alipay"),1002,true).id);assertNotEquals(e.id,x.submit(c("c","a11y",type=1),1003,true).id) }
 @Test fun `活动状态超过30秒仍有所有者`() { val x=CaptureCoordinator();val e=x.submit(c("a","a11y"),1000,true);x.ready(1000);assertEquals(e.id,x.submit(c("n","notif"),50000,true).id);assertTrue(x.ready(50000).isEmpty()) }
 @Test fun `入账后才标记成功`() { val x=CaptureCoordinator();val e=x.submit(c("a","a11y"),1000,true);x.ready(1000);x.pendingCommit(e.id);assertEquals(CaptureState.PENDING_COMMIT,e.state);x.finish(e.id,"committed",2000);assertEquals(CaptureState.COMMITTED,e.state) }
 @Test fun `用户跳过不被通知唤醒`() { val x=CaptureCoordinator();val e=x.submit(c("a","a11y"),1000,true);x.ready(1000);x.finish(e.id,"skipped",1200);x.submit(c("n","notif"),1300,true);assertTrue(x.ready(1300).isEmpty()) }
 @Test fun `主渠道失败可用通知补救`() { val x=CaptureCoordinator();val e=x.submit(c("a","a11y"),1000,true);x.submit(c("n","notif"),1001,true);x.ready(1001);x.pendingCommit(e.id);x.finish(e.id,"failed",2000);assertEquals("n",x.ready(2000).single().selected!!.token) }
 @Test fun `同条通知重放不新建流程`() { val x=CaptureCoordinator();val n=c("n","notif");val e=x.submit(n,1000,false);x.ready(1000);assertEquals(e.id,x.submit(n,2000,false).id);assertTrue(x.ready(2000).isEmpty()) }
 @Test fun `关联不唯一时不强行合并`() { val x=CaptureCoordinator();x.submit(c("a1","a11y"),1000,true);x.submit(c("a2","a11y"),1001,true);x.submit(c("n","notif"),1002,true);assertEquals(3,x.entries.size) }
 @Test fun `进程恢复重建未决展示但保留待入账状态`() { val x=CaptureCoordinator();val e=x.submit(c("a","a11y"),1000,true);x.ready(1000);x.recover(2000);assertEquals(1,x.ready(2000).size);x.pendingCommit(e.id);x.recover(3000);assertTrue(x.ready(3000).isEmpty()) }
 @Test fun `通知同key更新合并但不能链式延长时间窗口`() { val x=CaptureCoordinator();val e=x.submit(c("k@1000","notif"),1000,true);assertEquals(e.id,x.submit(c("k@14000","notif",at=14000),14000,true).id);assertNotEquals(e.id,x.submit(c("k@26000","notif",at=26000),26000,true).id) }
 @Test fun `通知优先取实付而非余额或原价`() { assertEquals(80.0,CaptureMetadata.amount("账户余额¥200，原价100元，实付80元")!!,.001);assertEquals(10.0,CaptureMetadata.amount("余额¥500.00，扣款成功10.00元")!!,.001) }
 @Test fun `优惠到账不会把扣款误判收入`() { assertEquals(0,CaptureMetadata.direction("扣款成功10元，优惠红包已到账"));assertNull(CaptureMetadata.direction("付款成功10元，收入10元")) }
 @Test fun `只有余额或多个冲突金额不生成通知候选`() { assertNull(CaptureMetadata.amount("可用余额¥200.00"));assertNull(CaptureMetadata.amount("消费10元，消费20元")) }
 @Test fun `多笔交易串行展示且不会挤掉待处理项`() { val x=CaptureCoordinator(); repeat(8) { x.submit(c("a$it","a11y",amount=it+1.0),1000,true) }; repeat(8) { val e=x.ready(1000).single(); assertTrue(x.ready(1000).isEmpty()); x.pendingCommit(e.id) }; assertEquals(8,x.entries.values.count { it.state==CaptureState.PENDING_COMMIT }) }
 @Test fun `未知方向候选不能桥接冲突的收支交易`() { val x=CaptureCoordinator();val e=x.submit(c("n","notif",type=null),1000,true);assertEquals(e.id,x.submit(c("a","a11y",type=0),1001,true).id);assertNotEquals(e.id,x.submit(c("b","a11y",type=1),1002,true).id) }
}
