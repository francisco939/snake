// assets/charts.js
(function () {
  var style = getComputedStyle(document.documentElement);
  var accent = style.getPropertyValue('--accent').trim();
  var accent2 = style.getPropertyValue('--accent2').trim();
  var ink = style.getPropertyValue('--ink').trim();
  var muted = style.getPropertyValue('--muted').trim();
  var rule = style.getPropertyValue('--rule').trim();
  var bg2 = style.getPropertyValue('--bg2').trim();

  var el = document.getElementById('chart-radar');
  if (!el) return;
  var chart = echarts.init(el, null, { renderer: 'svg' });
  chart.setOption({
    animation: false,
    tooltip: { appendToBody: true },
    legend: {
      bottom: 0,
      textStyle: { color: muted, fontSize: 12 },
      itemWidth: 18,
      itemHeight: 10
    },
    radar: {
      indicator: [
        { name: '核心玩法', max: 10 },
        { name: '反馈与动效', max: 10 },
        { name: '教学闭环', max: 10 },
        { name: '界面与视觉', max: 10 },
        { name: '工程与测试', max: 10 },
        { name: '双端适配', max: 10 },
        { name: '内容与重玩', max: 10 },
        { name: '可配置性', max: 10 }
      ],
      radius: '64%',
      center: ['50%', '52%'],
      splitNumber: 5,
      axisName: { color: muted, fontSize: 13 },
      splitLine: { lineStyle: { color: rule } },
      splitArea: { areaStyle: { color: ['transparent', bg2 + '55'] } },
      axisLine: { lineStyle: { color: rule } }
    },
    series: [{
      type: 'radar',
      data: [
        {
          value: [9.0, 8.5, 8.5, 8.5, 8.5, 8.0, 4.5, 3.0],
          name: 'v1.0',
          symbol: 'none',
          lineStyle: { color: muted, width: 1.5, type: 'dashed' },
          itemStyle: { color: muted },
          areaStyle: { color: 'transparent' }
        },
        {
          value: [9.0, 9.0, 9.0, 8.5, 9.0, 8.5, 7.0, 7.5],
          name: 'v2.0',
          symbol: 'circle',
          symbolSize: 5,
          lineStyle: { color: accent, width: 2.5 },
          itemStyle: { color: accent },
          areaStyle: { color: accent + '33' },
          label: {
            show: true,
            color: ink,
            fontSize: 12,
            formatter: function (p) { return p.value; }
          }
        }
      ]
    }]
  });
  window.addEventListener('resize', function () { chart.resize(); });
})();
