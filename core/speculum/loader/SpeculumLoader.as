package speculum.loader
{
	import flash.display.DisplayObject;
	import flash.display.Loader;
	import flash.display.LoaderInfo;
	import flash.display.MovieClip;
	import flash.events.DataEvent;
	import flash.events.Event;
	import flash.globalization.DateTimeFormatter;
	import flash.globalization.LocaleID;
	import flash.net.URLLoader;
	import flash.net.URLRequest;
	import flash.system.ApplicationDomain;
	import flash.system.LoaderContext;
	import flash.system.Security;
	import flash.utils.getDefinitionByName;
	import flash.utils.setTimeout;
	import unit4399.events.*;

	/**
	 * 4399 平台对象模拟器（Main.swf 主类）。
	 *
	 * 平台 API 的取值参考了 yinshaoze/zmxy-lx 的 Main.swf（反编译后重写）：
	 * 余额固定、主动推送余额事件、公会/排行榜/双人档全部返回成功事件，
	 * 避免游戏 UI 等在“请等待”。
	 */
	public class SpeculumLoader extends MovieClip
	{
		private var _loaderContext:LoaderContext;
		private var _loader:Loader;
		private var game:* = null;
		private var config:Object = null;
		private var formatter:DateTimeFormatter = new DateTimeFormatter(LocaleID.DEFAULT);

		/** 游戏币/点券余额，固定值：充值不叠加、消费不扣减 */
		private const BALANCE:Number = 50000;

		private var logInfo:Object = null;

		/** 双人档/邀请好友：本地直接给一个“已登录”的假账号 */
		public var isSecondaryLog:Object = {
				uid: 1,
				name: "test",
				nickName: "test"
			};

		public function SpeculumLoader(params:Object = null):void
		{
			super();
			Security.allowDomain("*");
			Security.allowInsecureDomain("*");
			this.formatter.setDateTimePattern("yyyy-MM-dd HH:mm:ss");
			addEventListener(Event.ADDED_TO_STAGE, this.loadConfig);
		}

		private function loadConfig(e:Event):void
		{
			removeEventListener(Event.ADDED_TO_STAGE, this.loadConfig);
			var loader:URLLoader = new URLLoader();
			loader.addEventListener(Event.COMPLETE, this.loadGame);
			loader.load(new URLRequest("game.json"));
		}

		private function loadGame(e:Event):void
		{
			trace("loadGame");
			removeEventListener(Event.COMPLETE, this.loadGame);
			this.config = JSON.parse(e.target.data);

			var loader:Loader = new Loader();
			loader.contentLoaderInfo.addEventListener(Event.COMPLETE, this.onLoadComplete);
			loader.load(new URLRequest(this.config.gamefile), new LoaderContext(false, ApplicationDomain.currentDomain));
		}

		private function onLoadComplete(e:Event):void
		{
			trace("onLoadComplete");
			removeEventListener(Event.COMPLETE, this.onLoadComplete);
			var loaderInfo:LoaderInfo = LoaderInfo(e.target);
			this.game = loaderInfo.content;
			try
			{
				this.game.setHold(this);
			}
			catch (e:Error)
			{
				trace(e);
			}
			this.addChild(this.game as DisplayObject);
			trace("ok");

			// 游戏起来后主动把余额/公会数据推一遍，省得它一直等
			var self:SpeculumLoader = this;
			setTimeout(function():void
				{
					self.pushMoneyEvents();
					self.initUnion();
					self.initUnionMembers();
				}, 1500);
			// 等 union 事件被游戏处理完再补 VO/兜底写 score，否则 honorName 还是空的
			setTimeout(function():void
				{
					self.ensureUnionMemberVo();
				}, 2600);
		}

		/* ==================== 平台基础信息 ==================== */

		public function get isLog():Object
		{
			trace("isLog");
			return this.logInfo;
		}

		public function showLogPanel():void
		{
			trace("showLogPanel");
			var log:Object = {
					uid: 1,
					name: "test"
				};
			this.logInfo = log;
			setTimeout(function():void
				{
					stage.dispatchEvent(new SaveEvent(SaveEvent.LOG, log));
				}, 500);
		}

		public function getServerTime():void
		{
			trace("getServerTime");
			setTimeout(function():void
				{
					stage.dispatchEvent(new DataEvent("serverTimeEvent", false, false, formatter.format(new Date())));
				}, 1000);
		}

		/* ==================== 存档 ==================== */

		public function getData(ui:Boolean = true, index:Number = 0):void
		{
			trace("getData");
			var request:URLRequest = new URLRequest(config.server + "http://api.speculum.fake/save/get/" + index);
			var loader:URLLoader = new URLLoader();
			loader.addEventListener(Event.COMPLETE, function(e:Event):void
				{
					stage.dispatchEvent(new SaveEvent(SaveEvent.SAVE_GET, JSON.parse(e.target.data).data, true, false));
				});
			loader.load(request);
		}

		public function getList():void
		{
			trace("getList");
			var request:URLRequest = new URLRequest(config.server + "http://api.speculum.fake/save/list");
			var loader:URLLoader = new URLLoader();
			loader.addEventListener(Event.COMPLETE, function(e:Event):void
				{
					stage.dispatchEvent(new SaveEvent(SaveEvent.SAVE_LIST, JSON.parse(e.target.data), true, false));
				});
			loader.load(request);
		}

		public function saveData(title:String, data:Object, ui:Boolean = true, index:int = 0):void
		{
			trace("saveData");
			var request:URLRequest = new URLRequest(config.server + "http://api.speculum.fake/save/save");
			request.method = "POST";
			request.data = JSON.stringify( {
						"index": index,
						"title": title,
						"data": data,
						"datetime": formatter.format(new Date())
					});
			request.contentType = "application/json";
			var loader:URLLoader = new URLLoader();
			loader.addEventListener(Event.COMPLETE, function(e:Event):void
				{
					stage.dispatchEvent(new SaveEvent(SaveEvent.SAVE_SET, true, true, false));
				});
			loader.load(request);
		}

		/* 双人档（二次登录）存档：直接复用本地的伪存档服务 */
		public function getSecondarySaveList(... rest):void
		{
			trace("getSecondarySaveList");
			var self:SpeculumLoader = this;
			var request:URLRequest = new URLRequest(this.config.server + "http://api.speculum.fake/save/list");
			var loader:URLLoader = new URLLoader();
			loader.addEventListener(Event.COMPLETE, function(e:Event):void
				{
					var list:Array = JSON.parse(e.target.data) as Array;
					if (list == null)
					{
						list = [];
					}
					self.stage.dispatchEvent(new SecondaryEvent(SecondaryEvent.SAVE_LIST, {
							code: "30000",
							data: list
						}, true, false));
				});
			loader.load(request);
		}

		public function getSecondaryData(index:Number = 0):void
		{
			trace("getSecondaryData: " + index);
			var self:SpeculumLoader = this;
			var request:URLRequest = new URLRequest(this.config.server + "http://api.speculum.fake/save/get/" + index);
			var loader:URLLoader = new URLLoader();
			loader.addEventListener(Event.COMPLETE, function(e:Event):void
				{
					var entry:Object = JSON.parse(e.target.data).data;
					if (entry == null)
					{
						self.stage.dispatchEvent(new SecondaryEvent(SecondaryEvent.SAVE_GET, {code: "99999"}, true, false));
					}
					else
					{
						self.stage.dispatchEvent(new SecondaryEvent(SecondaryEvent.SAVE_GET, {
								code: "40000",
								data: entry
							}, true, false));
					}
				});
			loader.load(request);
		}

		public function secondaryLogOut(... rest):void
		{
			trace("secondaryLogOut");
			var self:SpeculumLoader = this;
			setTimeout(function():void
				{
					self.stage.dispatchEvent(new SecondaryEvent(SecondaryEvent.LOG_OUT, {code: "20000"}, true, false));
				}, 300);
		}

		public function showSecondaryLogPanel(... rest):void
		{
			trace("showSecondaryLogPanel");
		}

		public function userLogOut(... rest):void
		{
			trace("userLogOut");
			stage.dispatchEvent(new Event("userLoginOut"));
		}

		/* ==================== 货币 ==================== */

		private function pushMoneyEvents():void
		{
			var balance:Number = this.BALANCE;
			stage.dispatchEvent(new PayEvent(PayEvent.GET_MONEY, {balance: balance}, true, false));
			stage.dispatchEvent(new PayEvent(PayEvent.RECHARGED_MONEY, {balance: balance}, true, false));
			stage.dispatchEvent(new PayEvent(PayEvent.PAIED_MONEY, {balance: balance}, true, false));
		}

		public function getBalance():void
		{
			trace("getBalance");
			var self:SpeculumLoader = this;
			setTimeout(function():void
				{
					self.stage.dispatchEvent(new PayEvent(PayEvent.GET_MONEY, {balance: self.BALANCE}, true, false));
				}, 500);
		}

		public function decMoney_As3(... rest):void
		{
			trace("decMoney_As3 (余额固定 " + this.BALANCE + ")");
			var self:SpeculumLoader = this;
			setTimeout(function():void
				{
					self.stage.dispatchEvent(new PayEvent(PayEvent.DEC_MONEY, {balance: self.BALANCE}, true, false));
				}, 400);
		}

		public function payMoney_As3(... rest):void
		{
			trace("payMoney_As3 (余额固定 " + this.BALANCE + ")");
			this.pushMoneyEvents();
		}

		public function getPaiedMoney(... rest):void
		{
			trace("getPaiedMoney");
			var self:SpeculumLoader = this;
			setTimeout(function():void
				{
					self.stage.dispatchEvent(new PayEvent(PayEvent.PAIED_MONEY, {balance: self.BALANCE}, true, false));
				}, 500);
		}

		public function getTotalPaiedFun(exInfo:Object = null):void
		{
			trace("getTotalPaiedFun");
			var self:SpeculumLoader = this;
			setTimeout(function():void
				{
					self.stage.dispatchEvent(new PayEvent(PayEvent.PAIED_MONEY, {balance: self.BALANCE}, true, false));
				}, 500);
		}

		public function getTotalRechargedFun(exInfo:Object = null):void
		{
			trace("getTotalRechargedFun");
			var self:SpeculumLoader = this;
			setTimeout(function():void
				{
					self.stage.dispatchEvent(new PayEvent(PayEvent.RECHARGED_MONEY, {balance: self.BALANCE}, true, false));
				}, 500);
		}

		public function getStoreState():void
		{
			trace("getStoreState");
			setTimeout(function():void
				{
					stage.dispatchEvent(new DataEvent("StoreStateEvent", false, false, "1"));
				}, 500);
		}

		public function buyPropNd(param1:Object):void
		{
			trace("buyPropNd");
			param1.balance = this.BALANCE;
			setTimeout(function():void
				{
					stage.dispatchEvent(new ShopEvent(ShopEvent.SHOP_BUY_ND, param1, true, false));
				}, 500);
		}

		/* ==================== 公会 ==================== */

		private function unionEvent(type:String, apiName:String, payload:*, delayMs:int = 300):void
		{
			var self:SpeculumLoader = this;
			setTimeout(function():void
				{
					self.stage.dispatchEvent(new UnionEvent(type, {
							apiName: apiName,
							data: JSON.stringify(payload)
						}, true, false));
				}, delayMs);
		}

		/** 联盟贡献点固定值：兑换不扣减，每次操作后重新推一遍 */
		private static const UNION_CONTRIBUTION:int = 1000;

		/** 本地伪造的“我的联盟”，unionInfo.id 非 0 才算有联盟，贡献值才会写进 honorData.score */
		private function ownUnionPayload():Object
		{
			return {
					unionInfo: {
						id: 1001,
						gameId: 1,
						uId: 1,
						username: "test",
						title: "半山联盟",
						level: 1,
						experience: 0,
						contribution: UNION_CONTRIBUTION,
						count: 1,
						extra: "{}"
					},
					member: {
						uId: 1,
						unionId: 1001,
						username: "test",
						nickName: "test",
						index: 0,
						contribution: UNION_CONTRIBUTION,
						roleId: 0,
						extra: "{}"
					}
				};
		}

		/** 把“我的联盟 + 贡献 1000”重新推给游戏，抵消本地兑换造成的扣减 */
		private function refreshUnion(delayMs:int = 600):void
		{
			this.unionEvent(UnionEvent.UNION_VISITOR_SUCCESS, "own_union", this.ownUnionPayload(), delayMs);
			var self:SpeculumLoader = this;
			setTimeout(function():void
				{
					self.ensureUnionMemberVo();
				}, delayMs + 100);
		}

		private function initUnion(delayMs:int = 300):void
		{
			this.unionEvent(UnionEvent.UNION_VISITOR_SUCCESS, "own_union", this.ownUnionPayload(), delayMs);
		}

		private function initUnionMembers(delayMs:int = 500):void
		{
			this.unionEvent(UnionEvent.UNION_MEMBER_SUCCESS, "member_list", [], delayMs);
		}

		/**
		 * 公会 UI 会直接访问 UnionManager.unionInfo.memberVo，
		 * 这里用反射补一个实例，避免空引用把面板卡死。
		 */
		private function ensureUnionMemberVo():void
		{
			try
			{
				var umClass:Class = Class(getDefinitionByName("union.model.UnionManager"));
				var um:Object = umClass["getIns"]();
				if (um == null)
				{
					return;
				}
				var info:Object = um["unionInfo"];
				if (info == null)
				{
					return;
				}
				if (info["memberVo"] == null)
				{
					var mvClass:Class = Class(getDefinitionByName("union.model.vo.MemberVo"));
					info["memberVo"] = new mvClass();
				}
				// 兜底：直接写 honorData.score（联盟商店/贡献栏读的是它）
				var cfgClass:Class = Class(getDefinitionByName("config.Config"));
				var cfg:Object = cfgClass["getInstance"]();
				if (cfg != null && cfg["honorData"] != null)
				{
					cfg["honorData"]["score"] = UNION_CONTRIBUTION;
					trace("honorData.score = " + cfg["honorData"]["score"] + ", unionName = " + cfg["honorData"]["honorName"]);
				}
			}
			catch (e:Error)
			{
				trace("ensureUnionMemberVo failed: " + e);
			}
		}

		public function getVariables(idx:int, ids:Array):void
		{
			trace("getVariables, idx: " + idx + ", ids: " + ids);
			var payload:Array = [];
			if (ids != null)
			{
				for (var i:int = 0; i < ids.length; i++)
				{
					payload.push( {
							id: ids[i],
							value: "0"
						});
				}
			}
			this.unionEvent(UnionEvent.UNION_VARIABLES_SUCCESS, "get_variables", payload);
		}

		public function getOwnUnion(... rest):void
		{
			trace("getOwnUnion");
			this.unionEvent(UnionEvent.UNION_VISITOR_SUCCESS, "own_union", this.ownUnionPayload(), 300);
		}

		public function unionCreate(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_VISITOR_SUCCESS, "create_union", false);
		}

		public function getUnionList(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_VISITOR_SUCCESS, "list_union", []);
		}

		public function applyUnion(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_VISITOR_SUCCESS, "apply_union", false);
		}

		public function getUnionMembers(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_MEMBER_SUCCESS, "member_list", []);
		}

		public function quitUion(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_MEMBER_SUCCESS, "quit_union", true);
		}

		public function usePersonalContribution(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_MEMBER_SUCCESS, "use_pesonal_contribution", 0);
			this.refreshUnion();
		}

		public function setMemberExtra(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_MEMBER_SUCCESS, "union_extra_change", true);
		}

		public function setUnionExtra(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_MEMBER_SUCCESS, "union_extra_change", true);
		}

		public function doTask(... rest):void
		{
			this.initUnionMembers(250);
			this.ensureUnionMemberVo();
			this.unionEvent(UnionEvent.UNION_GROW_SUCCESS, "union_task", false, 400);
			this.refreshUnion();
		}

		public function doExchange(... rest):void
		{
			this.initUnionMembers(250);
			this.ensureUnionMemberVo();
			this.unionEvent(UnionEvent.UNION_GROW_SUCCESS, "union_exchange", false, 400);
			this.refreshUnion();
		}

		public function getTaskValue(... rest):void
		{
			this.initUnionMembers(250);
			this.ensureUnionMemberVo();
			this.unionEvent(UnionEvent.UNION_GROW_SUCCESS, "union_task_complete", {}, 400);
		}

		public function getApplyList(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_MASTER_SUCCESS, "union_apply_list", []);
		}

		public function auditMember(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_MASTER_SUCCESS, "union_member_audit", false);
		}

		public function applyMultiAudit(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_MASTER_SUCCESS, "union_multi_member_audit", false);
		}

		public function removeMember(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_MASTER_SUCCESS, "union_remove_member", false);
		}

		public function dissolveUnion(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_MASTER_SUCCESS, "union_dissolve", false);
		}

		public function useUnionContribution(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_MASTER_SUCCESS, "use_union_contribution", 0);
			this.refreshUnion();
		}

		public function transferUnion(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_MASTER_SUCCESS, "union_transfer", false);
		}

		public function getUnionLog(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_VISITOR_SUCCESS, "union_log", []);
		}

		public function getRoleList(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_ROLE_SUCCESS, "set_role", []);
		}

		public function setRole(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_ROLE_SUCCESS, "set_role", true);
		}

		public function doVariable(... rest):void
		{
			this.unionEvent(UnionEvent.UNION_VARIABLES_SUCCESS, "change_variable", true);
		}

		/* ==================== 排行榜 ==================== */

		public function getRankListsData(... rest):void
		{
			trace("getRankListsData");
			var self:SpeculumLoader = this;
			setTimeout(function():void
				{
					self.stage.dispatchEvent(new RankListEvent(RankListEvent.RANKLIST_SUCCESS, {
							apiName: "4",
							data: []
						}, true, false));
				}, 300);
		}

		public function getRankListByOwn(... rest):void
		{
			trace("getRankListByOwn");
			var self:SpeculumLoader = this;
			setTimeout(function():void
				{
					self.stage.dispatchEvent(new RankListEvent(RankListEvent.RANKLIST_SUCCESS, {
							apiName: "2",
							data: []
						}, true, false));
				}, 300);
		}

		public function submitScoreToRankLists(idx:uint, rankInfoAry:Array):void
		{
			trace("submitScoreToRankLists, idx: " + idx + ", rankInfoAry: " + rankInfoAry);
			setTimeout(function():void
				{
					stage.dispatchEvent(new RankListEvent(RankListEvent.RANKLIST_SUCCESS, {
							apiName: "3",
							data: [ {
									code: "1",
									message: "NOT SUPPORTED"
								}]
						}, true, false));
				}, 500);
		}
	}
}
