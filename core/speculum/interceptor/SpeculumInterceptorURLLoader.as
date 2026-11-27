package speculum.interceptor
{
	import flash.net.URLLoader;
	import flash.net.URLRequest;
	import flash.events.Event;

	public class SpeculumInterceptorURLLoader extends URLLoader
	{
		/** game.json 只读一次：每次加载都读盘会让首屏明显变慢 */
		private static var configCache:Object = null;

		private var request:URLRequest = null;

		public override function load(request:URLRequest):void
		{
			trace("Intercept: " + request.url);
			this.request = request;
			if (configCache != null)
			{
				this.onResult(configCache);
				return;
			}
			var configLoader:URLLoader = new URLLoader();
			configLoader.addEventListener(Event.COMPLETE, this.onLoadedConfig);
			configLoader.load(new URLRequest("game.json"));
		}

		private function onLoadedConfig(event:Event):void
		{
			configCache = JSON.parse(event.target.data);
			this.onResult(configCache);
		}

		private function onResult(config:Object):void
		{
			// modify request
			this.request.url = config.server + this.request.url;
			trace("Intercepted: " + this.request.url);
			super.load(this.request);
		}
	}
}
